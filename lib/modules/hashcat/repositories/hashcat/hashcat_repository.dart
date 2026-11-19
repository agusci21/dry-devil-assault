import 'dart:async';
import 'dart:math';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/storage/i_hashcat_job_store.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_arguments.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_device_parser.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_potfile_parser.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_restore_parser.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_ssid_candidates.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_status_parser.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_live_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';

/// `IHashcatRepository` sobre [IProcessRunner], archivos del job y Hive.
///
/// Sólo mantiene un run activo a la vez (objetivo: Pi Zero 2 W, 512 MB). Las
/// líneas de stdout/stderr se guardan en un ring buffer de [maxBufferedLines]
/// para que el poll de la UI no crezca sin límite.
final class HashcatRepository implements IHashcatRepository {
  HashcatRepository({
    required IProcessRunner processRunner,
    required IHashcatFiles files,
    required IHashcatResources resources,
    required IHashcatJobStore jobStore,
    IAppLogger? logger,
    DateTime Function()? clock,
    String Function()? idGenerator,
  }) : _processRunner = processRunner,
       _files = files,
       _resources = resources,
       _jobStore = jobStore,
       _logger = logger ?? const NoopAppLogger(),
       _clock = clock ?? DateTime.now,
       _idGenerator = idGenerator ?? _defaultId;

  /// Líneas de consola conservadas en memoria para el poll de la UI.
  static const int maxBufferedLines = 2000;

  /// Intervalo mínimo entre escrituras de progreso en Hive.
  static const Duration persistInterval = Duration(seconds: 30);

  /// Tope de trabajos devueltos por [loadJobs].
  static const int maxLoadedJobs = 50;

  /// Retención de trabajos en la caja `hashcat_jobs`.
  ///
  /// Al cargar se eliminan los jobs cuya fecha más reciente ([HashcatJob.updatedAt]
  /// o [HashcatJob.createdAt]) sea anterior a `ahora - jobRetention`. Un job
  /// exactamente en el límite se conserva.
  static const Duration jobRetention = Duration(days: 30);

  final IProcessRunner _processRunner;
  final IHashcatFiles _files;
  final IHashcatResources _resources;
  final IHashcatJobStore _jobStore;
  final IAppLogger _logger;
  final DateTime Function() _clock;
  final String Function() _idGenerator;

  String? _activeJobId;
  IProcessHandle? _processHandle;
  HashcatJob? _activeJob;
  final List<HashcatConsoleLine> _lines = [];
  int _firstLineIndex = 0;
  int _nextLine = 0;
  HashcatStatusSnapshot? _snapshot;
  bool _paused = false;
  int? _exitCode;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  DateTime? _lastPersist;

  /// Última vista de un run terminado, para que la UI lea el resultado final
  /// aunque el proceso ya no esté activo.
  HashcatLiveStatus? _lastStatus;

  @override
  Future<Result<List<HashcatDevice>>> detectDevices() async {
    try {
      final result = await _processRunner.run('hashcat', const ['-I']);
      final devices = HashcatDeviceParser.parse(
        '${result.stdout}\n${result.stderr}',
      );
      // Algunos ICDs hacen que hashcat salga con error después de listar los
      // dispositivos: si el parser encontró alguno, la detección fue útil.
      if (devices.isEmpty) {
        return const Failure(NotFound('hashcat_unavailable'));
      }
      return Success(List<HashcatDevice>.unmodifiable(devices));
    } catch (_) {
      return const Failure(NotFound('hashcat_unavailable'));
    }
  }

  @override
  Future<Result<HashcatWordlistCatalog>> listWordlists(
    ListHashcatWordlistsQuery query,
  ) async {
    try {
      final wordlists = await _resources.listWordlists(
        customDirectory: query.customDirectory,
      );
      final candidates = HashcatSsidCandidates.generate(query.ssids);
      return Success(
        HashcatWordlistCatalog(
          wordlists: List<HashcatWordlist>.unmodifiable(wordlists),
          ssidCandidates: List<String>.unmodifiable(candidates),
        ),
      );
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_wordlist_list_failed'));
    }
  }

  @override
  Future<Result<String>> writeSsidWordlist(WriteSsidWordlistQuery query) async {
    try {
      final path = await _resources.writeSsidWordlist(
        query.jobId,
        query.candidates,
      );
      return Success(path);
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_ssid_wordlist_failed'));
    }
  }

  @override
  Future<Result<HashcatJob>> startJob(StartHashcatJobCommand command) async {
    final config = command.config;
    if (_hasInvalidConfig(config)) {
      return const Failure(InvalidOperation('hashcat_invalid_config'));
    }
    if (_activeJobId != null) {
      return const Failure(InvalidOperation('hashcat_job_active'));
    }

    try {
      if (!await _files.exists(config.hashPath)) {
        return const Failure(NotFound('hashcat_hash_missing'));
      }
      if (!await _files.exists(config.wordlistPath)) {
        return const Failure(NotFound('hashcat_wordlist_missing'));
      }
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_files_unavailable'));
    }

    final ruleIds = _uniqueIds(config.ruleIds);
    List<String> resolvedRulePaths;
    try {
      resolvedRulePaths = await _resolveRules(ruleIds);
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_rules_failed'));
    }

    final jobId = config.jobId.trim().isEmpty
        ? _idGenerator()
        : config.jobId.trim();
    HashcatJobPaths paths;
    try {
      paths = await _files.prepare(jobId);
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_job_prepare_failed'));
    }

    final resolvedConfig = config.copyWith(
      jobId: jobId,
      sessionName: config.sessionName.trim().isEmpty
          ? jobId
          : config.sessionName,
      ruleIds: ruleIds,
      resolvedRulePaths: resolvedRulePaths,
      workdir: paths.directoryPath,
      restoreFilePath: paths.restoreFilePath,
      potfilePath: paths.potfilePath,
      outfilePath: paths.outfilePath,
    );
    if (resolvedConfig.validationErrors.isNotEmpty) {
      return const Failure(InvalidOperation('hashcat_invalid_config'));
    }

    final processCommand = HashcatArguments.command(resolvedConfig);
    IProcessHandle handle;
    try {
      handle = await _processRunner.start(
        processCommand.executable,
        processCommand.arguments,
      );
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_start'));
    }

    final now = _clock();
    final job = HashcatJob(
      id: jobId,
      createdAt: now,
      updatedAt: now,
      targetLabel: config.targetLabel,
      ssid: config.ssid,
      hashPath: config.hashPath,
      hashMode: config.hashMode,
      profileId: config.profile.id,
      wordlistPath: config.wordlistPath,
      wordlistSource: _wordlistSource(config, paths),
      ruleIds: ruleIds,
      deviceId: config.device.deviceId,
      deviceName: config.device.name,
      deviceType: config.device.type,
      autoPauseEnabled: config.autoPauseEnabled,
      tempThresholdC: config.tempThresholdC,
      status: HashcatJobStatus.running,
      sessionName: resolvedConfig.sessionName,
      restoreFilePath: paths.restoreFilePath,
      potfilePath: paths.potfilePath,
      outfilePath: paths.outfilePath,
      startedAt: now,
    );

    _registerRun(job, handle, now);
    await _writeJob(job);
    return Success(job);
  }

  @override
  Future<Result<HashcatJob>> restoreJob(
    RestoreHashcatJobCommand command,
  ) async {
    if (_activeJobId != null) {
      return const Failure(InvalidOperation('hashcat_job_active'));
    }

    HashcatJob? job;
    try {
      job = await _findJob(command.jobId);
    } catch (_) {
      return const Failure(GenericError());
    }
    if (job == null) return const Failure(NotFound('hashcat_job_missing'));
    if (!job.isResumable) {
      return const Failure(InvalidOperation('hashcat_job_not_resumable'));
    }

    String restoreContent;
    try {
      restoreContent = await _files.readText(job.restoreFilePath);
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_restore_missing'));
    }
    if (!HashcatRestoreParser.isResumable(restoreContent)) {
      return const Failure(NotFound('hashcat_restore_missing'));
    }

    HashcatJobPaths paths;
    try {
      paths = await _files.prepare(job.id);
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_job_prepare_failed'));
    }

    final ruleIds = _uniqueIds(job.ruleIds);
    List<String> resolvedRulePaths;
    try {
      resolvedRulePaths = await _resolveRules(ruleIds);
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_rules_failed'));
    }

    final profile = HashcatEffortProfile.fromId(job.profileId);
    final config = HashcatRunConfig(
      hashPath: job.hashPath,
      hashMode: job.hashMode,
      jobId: job.id,
      sessionName: job.sessionName.trim().isEmpty ? job.id : job.sessionName,
      targetLabel: job.targetLabel,
      ssid: job.ssid,
      profile: profile,
      wordlistPath: job.wordlistPath,
      ruleIds: ruleIds,
      resolvedRulePaths: resolvedRulePaths,
      device: HashcatDevice(
        backendName: 'restore',
        deviceId: job.deviceId,
        type: job.deviceType,
        name: job.deviceName,
        vendor: '',
      ),
      autoPauseEnabled: job.autoPauseEnabled,
      tempThresholdC: job.tempThresholdC,
      workdir: paths.directoryPath,
      restoreFilePath: job.restoreFilePath,
      potfilePath: job.potfilePath,
      outfilePath: job.outfilePath,
      statusTimerSeconds: profile.statusTimerSeconds,
    );

    final processCommand = HashcatArguments.restoreCommand(config);
    IProcessHandle handle;
    try {
      handle = await _processRunner.start(
        processCommand.executable,
        processCommand.arguments,
      );
    } catch (_) {
      return const Failure(CouldNotExecute('hashcat_start'));
    }

    final now = _clock();
    final restored = job.copyWith(
      sessionName: config.sessionName,
      status: HashcatJobStatus.running,
      updatedAt: now,
      startedAt: job.startedAt ?? now,
      exitCode: null,
      error: null,
      finishedAt: null,
    );
    _registerRun(restored, handle, now);
    await _writeJob(restored);
    return Success(restored);
  }

  @override
  Future<Result<void>> controlJob(HashcatJobControlCommand command) async {
    final job = _activeJob;
    final handle = _processHandle;
    if (_activeJobId != command.jobId || job == null || handle == null) {
      return const Failure(NotFound('hashcat_job_not_active'));
    }

    switch (command.action) {
      case HashcatJobControlAction.pause:
        if (_paused) {
          return const Failure(InvalidOperation('hashcat_invalid_state'));
        }
        handle.pause();
        _paused = true;
        _activeJob = job.copyWith(
          status: HashcatJobStatus.paused,
          updatedAt: _clock(),
        );
      case HashcatJobControlAction.resume:
        if (!_paused) {
          return const Failure(InvalidOperation('hashcat_invalid_state'));
        }
        handle.resume();
        _paused = false;
        _activeJob = job.copyWith(
          status: HashcatJobStatus.running,
          updatedAt: _clock(),
        );
      case HashcatJobControlAction.stop:
        handle.interrupt();
        _paused = false;
        _activeJob = job.copyWith(
          status: HashcatJobStatus.stopped,
          updatedAt: _clock(),
        );
    }

    if (!await _persistActive()) return const Failure(GenericError());
    return const Success(null);
  }

  @override
  Future<Result<HashcatLiveStatus>> readStatus(
    HashcatLiveStatusQuery query,
  ) async {
    if (_activeJobId != null && _activeJobId == query.jobId) {
      final job = _activeJob;
      if (job == null) return const Failure(NotFound('hashcat_job_missing'));
      await _maybePersist();
      final findings = await _readPotfileFindings(job);
      return Success(_buildLiveStatus(query.fromLine, findings));
    }

    final lastStatus = _lastStatus;
    if (lastStatus != null && lastStatus.jobId == query.jobId) {
      return Success(_sliceStatus(lastStatus, query.fromLine));
    }

    try {
      final job = await _findJob(query.jobId);
      if (job == null) return const Failure(NotFound('hashcat_job_missing'));
      return Success(
        HashcatLiveStatus(
          jobId: job.id,
          status: job.status,
          lines: const [],
          fromLine: query.fromLine,
          nextLine: query.fromLine,
          truncated: false,
          findings: job.findings,
          exitCode: job.exitCode,
        ),
      );
    } catch (_) {
      return const Failure(GenericError());
    }
  }

  @override
  Future<Result<List<HashcatJob>>> loadJobs(LoadHashcatJobsQuery query) async {
    try {
      final cutoff = _clock().subtract(jobRetention);
      final jobs = <HashcatJob>[];
      for (final job in await _readJobs()) {
        // El run en curso no es un huérfano: se conserva tal cual.
        if (job.id != _activeJobId && _isExpired(job, cutoff)) {
          await _deleteExpired(job.id);
          continue;
        }
        jobs.add(await _normalizeJob(job));
      }
      jobs.sort((a, b) {
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        if (byUpdated != 0) return byUpdated;
        return b.id.compareTo(a.id);
      });
      return Success(
        List<HashcatJob>.unmodifiable(jobs.take(maxLoadedJobs).toList()),
      );
    } catch (_) {
      return const Failure(GenericError());
    }
  }

  @override
  Future<Result<List<HashcatJob>>> loadJobsForInsights() async {
    try {
      final jobs = await _readJobs();
      jobs.sort((a, b) {
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        if (byUpdated != 0) return byUpdated;
        return b.id.compareTo(a.id);
      });
      return Success(List<HashcatJob>.unmodifiable(jobs));
    } catch (_) {
      return const Failure(GenericError());
    }
  }

  /// Un job `running` sin proceso vivo es huérfano (la app se cerró o la
  /// sesión anterior murió): se devuelve `paused` para permitir reanudarlo y
  /// se reescribe para que no quede `running` para siempre.
  ///
  /// Un fallo del store no rompe la carga: se conserva el valor normalizado en
  /// memoria y se registra el warning.
  Future<HashcatJob> _normalizeJob(HashcatJob job) async {
    if (job.id == _activeJobId || job.status != HashcatJobStatus.running) {
      return job;
    }
    final normalized = job.copyWith(status: HashcatJobStatus.paused);
    if (!await _writeJob(normalized)) {
      _logger.warning(
        'hashcat.job.normalize_failed',
        'No se pudo persistir el job huérfano como pausado.',
        data: {'jobId': job.id},
      );
    }
    return normalized;
  }

  /// `true` si la fecha más reciente del job está estrictamente antes de
  /// [cutoff]. El límite exacto se conserva.
  bool _isExpired(HashcatJob job, DateTime cutoff) {
    final lastActivity = job.updatedAt.isAfter(job.createdAt)
        ? job.updatedAt
        : job.createdAt;
    return lastActivity.isBefore(cutoff);
  }

  /// La retención es best-effort: si el store falla, el job se omite de la
  /// lista pero la carga continúa.
  Future<void> _deleteExpired(String jobId) async {
    try {
      await _jobStore.delete(jobId);
    } catch (_) {
      _logger.warning(
        'hashcat.job.expire_failed',
        'No se pudo eliminar el job fuera de retención.',
        data: {'jobId': jobId},
      );
    }
  }

  @override
  Future<Result<void>> deleteJob(DeleteHashcatJobCommand command) async {
    final jobId = command.jobId;
    if (_activeJobId == jobId) {
      _processHandle?.interrupt();
      _clearRunState();
      _lastStatus = null;
    }
    try {
      await _jobStore.delete(jobId);
      await _files.deleteJob(jobId);
      return const Success(null);
    } catch (_) {
      return const Failure(GenericError());
    }
  }

  @override
  Future<Result<bool>> save(SaveHashcatJobCommand command) async {
    final job = command.job;
    // Un job activo (o el run en memoria) no se pisa: sus artefactos y su
    // progreso pertenecen al proceso vivo, no al documento importado.
    if (_activeJobId == job.id || job.status.isActive) {
      return const Failure(InvalidOperation('hashcat_job_active'));
    }
    if (!await _writeJob(job)) {
      return const Failure(CouldNotExecute('hashcat_job_save_failed'));
    }
    return const Success(true);
  }

  /// Errores que el repositorio puede arreglar por sí mismo.
  ///
  /// `workdir_required` y `rules_unresolved` se ignoran porque este método se
  /// evalúa antes de preparar el directorio y de copiar las reglas; la
  /// configuración final se vuelve a validar después.
  bool _hasInvalidConfig(HashcatRunConfig config) {
    return config.validationErrors.any(
      (error) => error != 'workdir_required' && error != 'rules_unresolved',
    );
  }

  List<String> _uniqueIds(List<String> ids) {
    final seen = <String>{};
    return [
      for (final id in ids)
        if (seen.add(id)) id,
    ];
  }

  Future<List<String>> _resolveRules(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final fileNames = [
      for (final id in ids)
        (HashcatRuleCatalog.byId(id) ?? HashcatRuleCatalog.fallback).fileName,
    ];
    return _resources.syncRules(fileNames);
  }

  HashcatWordlistSource _wordlistSource(
    HashcatRunConfig config,
    HashcatJobPaths paths,
  ) {
    final wordlistPath = config.wordlistPath;
    if (wordlistPath == paths.ssidWordlistPath) {
      return HashcatWordlistSource.ssid;
    }
    if (_baseName(wordlistPath) == IHashcatResources.bundledWordlistFileName) {
      return HashcatWordlistSource.bundled;
    }
    if (wordlistPath.startsWith(paths.directoryPath)) {
      return HashcatWordlistSource.custom;
    }
    return HashcatWordlistSource.system;
  }

  /// Último segmento de [path], independiente de la plataforma.
  String _baseName(String path) => path.split('/').last;

  void _registerRun(HashcatJob job, IProcessHandle handle, DateTime now) {
    _cancelSubscriptions();
    _resetBuffer();
    _lastStatus = null;
    _activeJobId = job.id;
    _activeJob = job;
    _processHandle = handle;
    _paused = false;
    _exitCode = null;
    _lastPersist = now;
    _stdoutSub = handle.stdoutLines.listen(
      (line) => _appendLine(line, isError: false),
    );
    _stderrSub = handle.stderrLines.listen(
      (line) => _appendLine(line, isError: true),
    );
    unawaited(_awaitExit(job.id, handle));
  }

  void _appendLine(String raw, {required bool isError}) {
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    if (line.isEmpty) return;
    _lines.add(HashcatConsoleLine(text: line, isError: isError));
    _nextLine++;
    if (_lines.length > maxBufferedLines) {
      _lines.removeAt(0);
      _firstLineIndex++;
    }
    if (isError) return;
    final parsed = HashcatStatusParser.parseLine(line);
    if (parsed == null) return;
    final snapshot = _mergeSnapshot(_snapshot, parsed);
    _snapshot = snapshot;
    final job = _activeJob;
    if (job != null) {
      _activeJob = job.copyWith(
        progressDone: snapshot.progressDone,
        progressTotal: snapshot.progressTotal,
        recoveredHashes: snapshot.recoveredHashes,
        totalHashes: snapshot.totalHashes,
      );
    }
  }

  /// Las actualizaciones de hashcat llegan línea a línea (`Progress`,
  /// `Speed`, `Recovered`), así que se conserva lo último conocido de cada
  /// campo en lugar de aceptar los ceros de un snapshot parcial.
  HashcatStatusSnapshot _mergeSnapshot(
    HashcatStatusSnapshot? previous,
    HashcatStatusSnapshot next,
  ) {
    if (previous == null) return next;
    return HashcatStatusSnapshot(
      status: next.status ?? previous.status,
      progressDone: _pick(next.progressDone, previous.progressDone),
      progressTotal: _pick(next.progressTotal, previous.progressTotal),
      recoveredHashes: _pick(next.recoveredHashes, previous.recoveredHashes),
      totalHashes: _pick(next.totalHashes, previous.totalHashes),
      speedHps: next.speedHps ?? previous.speedHps,
      etaSeconds: next.etaSeconds ?? previous.etaSeconds,
      estimatedStop: next.estimatedStop ?? previous.estimatedStop,
    );
  }

  int _pick(int next, int previous) => next > 0 ? next : previous;

  Future<void> _awaitExit(String jobId, IProcessHandle handle) async {
    int code;
    try {
      code = await handle.exitCode;
    } catch (_) {
      code = 4;
    }
    if (_activeJobId != jobId) return;
    await _finishRun(code);
  }

  Future<void> _finishRun(int code) async {
    final job = _activeJob;
    final jobId = _activeJobId;
    if (job == null || jobId == null) return;

    final now = _clock();
    final findings = await _readFinalFindings(job);
    final status = _statusForExit(code);
    final failed = status == HashcatJobStatus.failed;
    final finished = job.copyWith(
      status: status,
      updatedAt: now,
      finishedAt: now,
      exitCode: code,
      error: failed ? 'hashcat_exit_$code' : null,
      findings: findings,
      progressDone: _snapshot?.progressDone ?? job.progressDone,
      progressTotal: _snapshot?.progressTotal ?? job.progressTotal,
      recoveredHashes: _snapshot?.recoveredHashes ?? job.recoveredHashes,
      totalHashes: _snapshot?.totalHashes ?? job.totalHashes,
    );

    _exitCode = code;
    _lastStatus = HashcatLiveStatus(
      jobId: jobId,
      status: status,
      lines: List<HashcatConsoleLine>.unmodifiable(_lines),
      fromLine: _firstLineIndex,
      nextLine: _nextLine,
      truncated: _firstLineIndex > 0,
      snapshot: _snapshot,
      findings: findings,
      exitCode: code,
    );
    _clearRunState();
    await _writeJob(finished);
  }

  /// Mapeo documentado de los códigos de salida de hashcat:
  ///
  /// - `0` OK: el ataque terminó y las claves recuperadas están en el potfile.
  /// - `1` agotado: se probaron todos los candidatos sin recuperar más.
  /// - `2` abortado: SIGINT (botón Detener o Ctrl-C).
  /// - `3` checkpoint abort: se guardó restore y se puede reanudar.
  /// - `>=4` error: se marca `failed` con `hashcat_exit_<code>`.
  HashcatJobStatus _statusForExit(int code) {
    return switch (code) {
      0 => HashcatJobStatus.completed,
      1 => HashcatJobStatus.exhausted,
      2 => HashcatJobStatus.stopped,
      3 => HashcatJobStatus.paused,
      _ => HashcatJobStatus.failed,
    };
  }

  Future<List<HashcatFinding>> _readPotfileFindings(HashcatJob job) async {
    final byHash = <String, HashcatFinding>{};
    try {
      final potfile = await _files.readText(job.potfilePath);
      for (final finding in HashcatPotfileParser.parse(potfile)) {
        byHash[finding.hash] = finding;
      }
    } catch (_) {
      // Un potfile ilegible no debe romper el poll de estado.
    }
    return List<HashcatFinding>.unmodifiable(byHash.values);
  }

  Future<List<HashcatFinding>> _readFinalFindings(HashcatJob job) async {
    final byHash = <String, HashcatFinding>{};
    try {
      final potfile = await _files.readText(job.potfilePath);
      for (final finding in HashcatPotfileParser.parse(potfile)) {
        byHash[finding.hash] = finding;
      }
      final outfile = await _files.readText(job.outfilePath);
      for (final finding in HashcatPotfileParser.parse(outfile)) {
        byHash[finding.hash] = finding;
      }
    } catch (_) {
      // Los artefactos pueden no existir si el proceso murió antes de escribir.
    }
    return List<HashcatFinding>.unmodifiable(byHash.values);
  }

  HashcatLiveStatus _buildLiveStatus(
    int fromLine,
    List<HashcatFinding> findings,
  ) {
    final requested = fromLine.clamp(0, _nextLine).toInt();
    final start = requested > _firstLineIndex ? requested : _firstLineIndex;
    final offset = start - _firstLineIndex;
    final lines = offset >= _lines.length
        ? const <HashcatConsoleLine>[]
        : List<HashcatConsoleLine>.unmodifiable(_lines.sublist(offset));
    return HashcatLiveStatus(
      jobId: _activeJobId!,
      status: _activeJob!.status,
      lines: lines,
      fromLine: start,
      nextLine: _nextLine,
      truncated: fromLine < _firstLineIndex,
      snapshot: _snapshot,
      findings: findings,
      exitCode: _exitCode,
      paused: _paused,
    );
  }

  HashcatLiveStatus _sliceStatus(HashcatLiveStatus status, int fromLine) {
    final requested = fromLine.clamp(0, status.nextLine).toInt();
    final start = requested > status.fromLine ? requested : status.fromLine;
    final offset = start - status.fromLine;
    final lines = offset >= status.lines.length
        ? const <HashcatConsoleLine>[]
        : List<HashcatConsoleLine>.unmodifiable(status.lines.sublist(offset));
    return HashcatLiveStatus(
      jobId: status.jobId,
      status: status.status,
      lines: lines,
      fromLine: start,
      nextLine: status.nextLine,
      truncated: status.truncated,
      snapshot: status.snapshot,
      findings: status.findings,
      exitCode: status.exitCode,
      paused: status.paused,
    );
  }

  Future<void> _maybePersist() async {
    final job = _activeJob;
    if (job == null) return;
    final now = _clock();
    final last = _lastPersist;
    if (last != null && now.difference(last) < persistInterval) return;
    _lastPersist = now;
    final updated = job.copyWith(updatedAt: now);
    _activeJob = updated;
    await _writeJob(updated);
  }

  Future<bool> _persistActive() async {
    final job = _activeJob;
    if (job == null) return true;
    return _writeJob(job);
  }

  Future<bool> _writeJob(HashcatJob job) async {
    try {
      await _jobStore.write(job.id, job.toMap());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<HashcatJob?> _findJob(String jobId) async {
    for (final job in await _readJobs()) {
      if (job.id == jobId) return job;
    }
    return null;
  }

  Future<List<HashcatJob>> _readJobs() async {
    final documents = await _jobStore.readAll();
    final jobs = <HashcatJob>[];
    for (final document in documents) {
      final job = HashcatJob.fromMap(document);
      if (job != null) jobs.add(job);
    }
    return jobs;
  }

  void _cancelSubscriptions() {
    final stdoutSub = _stdoutSub;
    if (stdoutSub != null) unawaited(stdoutSub.cancel());
    _stdoutSub = null;
    final stderrSub = _stderrSub;
    if (stderrSub != null) unawaited(stderrSub.cancel());
    _stderrSub = null;
  }

  void _resetBuffer() {
    _lines.clear();
    _firstLineIndex = 0;
    _nextLine = 0;
    _snapshot = null;
  }

  void _clearRunState() {
    _cancelSubscriptions();
    _activeJobId = null;
    _processHandle = null;
    _activeJob = null;
    _resetBuffer();
    _paused = false;
    _exitCode = null;
    _lastPersist = null;
  }

  static final Random _random = Random();

  static String _defaultId() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final suffix = _random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return 'dd_${now}_$suffix';
  }
}
