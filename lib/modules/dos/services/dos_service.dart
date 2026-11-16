import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/repositories/dos/i_dos_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/probe_dos_capabilities_query.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/i_dos_history_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/find_dos_history_query.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/save_dos_run_command.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/supervisor/dos_process_supervisor.dart';

/// Process-backed DoS service: probes capabilities, validates each run against
/// the catalog and hands the validated argv to the supervisor.
///
/// It only orchestrates; the repository owns I/O and the supervisor owns the
/// single running process and its event stream. Errors stay normalized and no
/// payload, spoof source or local path is ever logged.
final class DosService implements IDosService {
  DosService({
    required IDosRepository repository,
    required IDosHistoryRepository historyRepository,
    required DosTechniqueCatalog catalog,
    required DosProcessSupervisor supervisor,
    IAppLogger? logger,
  }) : _repository = repository,
       _historyRepository = historyRepository,
       _catalog = catalog,
       _supervisor = supervisor,
       _logger = logger ?? const NoopAppLogger();

  static const int _defaultDurationSeconds = 30;
  static const int _minDurationSeconds = 1;
  static const int _maxDurationSeconds = 86400;

  /// Primitive operational parameters kept in the run history.
  ///
  /// Payloads, credentials and local filesystem paths never enter this list.
  static const List<String> _optionNames = [
    'flood',
    'randSource',
    'portSweep',
    'tcpFlag',
    'dataSize',
    'ttl',
    'sourcePort',
    'window',
    'fragment',
    'tos',
    'sourceIp',
    'dataLength',
    'path',
    'concurrency',
    'interval',
    'tls',
    'count',
  ];

  final IDosRepository _repository;
  final IDosHistoryRepository _historyRepository;
  final DosTechniqueCatalog _catalog;
  final DosProcessSupervisor _supervisor;
  final IAppLogger _logger;

  @override
  Stream<DosSessionEvent> get events => _supervisor.events;

  @override
  DosSession? get activeSession => _supervisor.activeSession;

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
    final result = await _repository.probeCapabilities(
      const ProbeDosCapabilitiesQuery(),
    );
    return switch (result) {
      Success(:final value) => CheckDosCapabilitiesSuccess(
        value.copyWith(activeSessionId: _supervisor.activeSession?.id),
      ),
      Failure(:final error) => CheckDosCapabilitiesFailed(error),
    };
  }

  @override
  Future<StartDosAttackOutput> start(StartDosAttackInput input) async {
    if (!input.confirmed) {
      return const StartDosAttackFailed(
        InvalidOperation('dos_confirmation_required'),
      );
    }
    if (_supervisor.activeSession != null) {
      return const StartDosAttackFailed(
        CouldNotExecute('dos_session_already_running'),
      );
    }

    final config = input.config;
    final spec = _catalog.byId(config.techniqueId);
    if (spec == null) {
      return const StartDosAttackFailed(
        InvalidOperation('dos_unknown_technique'),
      );
    }
    if (!_catalog.supportsFamily(spec.family)) {
      return const StartDosAttackFailed(
        InvalidOperation('dos_family_pending_backend'),
      );
    }

    final probe = await _repository.probeCapabilities(
      const ProbeDosCapabilitiesQuery(),
    );
    if (probe case Failure(:final error)) {
      return StartDosAttackFailed(error);
    }
    final capabilities = probe.valueOrNull;
    if (capabilities == null) {
      return const StartDosAttackFailed(GenericError());
    }

    final availability = _catalog.availability(spec, capabilities);
    if (!availability.available) {
      return StartDosAttackFailed(
        CouldNotExecute('dos_unavailable', details: availability.reason),
      );
    }

    if (spec.requires(DosRequirement.interface)) {
      final requestedInterface = config.stringParam('interface');
      final availableInterfaces = spec.requires(DosRequirement.monitorMode)
          ? capabilities.monitorInterfaces
          : capabilities.interfaces;
      if (requestedInterface != null &&
          !availableInterfaces.contains(requestedInterface)) {
        return const StartDosAttackFailed(
          InvalidOperation('dos_invalid_interface'),
        );
      }
    }

    final built = _catalog.builderFor(spec).build(config);
    final List<String> argv;
    switch (built) {
      case Success(:final value):
        argv = value;
      case Failure(:final error):
        return StartDosAttackFailed(error);
    }

    final duration = config.intParam('duration') ?? _defaultDurationSeconds;
    if (duration < _minDurationSeconds || duration > _maxDurationSeconds) {
      return const StartDosAttackFailed(
        InvalidOperation('dos_invalid_duration'),
      );
    }

    final sessionId = 'dos-${DateTime.now().microsecondsSinceEpoch}';
    final started = await _supervisor.start(
      sessionId: sessionId,
      config: config,
      argv: argv,
      limit: Duration(seconds: duration),
      onFinished: _persistRun,
    );
    return switch (started) {
      Success(:final value) => StartDosAttackSuccess(value),
      Failure(:final error) => StartDosAttackFailed(error),
    };
  }

  @override
  Future<StopDosAttackOutput> stop(StopDosAttackInput input) async {
    final result = await _supervisor.stop(sessionId: input.sessionId);
    return switch (result) {
      Success(:final value) => StopDosAttackSuccess(
        value.outcome,
        value.exitCode,
      ),
      Failure(:final error) => StopDosAttackFailed(error),
    };
  }

  @override
  Future<Result<List<DosRunRecord>>> history({int limit = 20}) {
    return _historyRepository.findAll(FindDosHistoryQuery(limit: limit));
  }

  Map<String, Object?> _runOptions(DosRunConfig config) {
    final options = <String, Object?>{};
    for (final name in _optionNames) {
      final value = config.param(name);
      if (value == null) continue;
      if (value is String || value is num || value is bool) {
        options[name] = value;
      }
    }
    return options;
  }

  Future<void> _persistRun(DosSession session, DosSessionFinished event) async {
    final spec = _catalog.byId(session.techniqueId);
    final config = session.config;
    final record = DosRunRecord(
      id: session.id,
      startedAt: session.startedAt,
      finishedAt: event.finishedAt,
      techniqueId: session.techniqueId,
      family: spec?.family ?? DosFamily.transport,
      target: config.target,
      port: config.intParam('port'),
      durationSeconds: config.intParam('duration'),
      rate: config.intParam('rate'),
      concurrency: config.intParam('concurrency'),
      interfaceName: config.stringParam('interface'),
      bssid: config.stringParam('bssid'),
      spoofSource: config.stringParam('spoofSource'),
      exitCode: event.exitCode,
      outcome: event.outcome,
      errorCode: event.errorCode,
      options: _runOptions(config),
    );

    final result = await _historyRepository.save(SaveDosRunCommand(record));
    if (result case Failure(:final error)) {
      _logger.warning(
        'dos.history_save_failed',
        'No se pudo persistir la corrida DoS.',
        data: <String, Object?>{
          'sessionId': session.id,
          'errorCode': error.code,
        },
      );
    }
  }
}
