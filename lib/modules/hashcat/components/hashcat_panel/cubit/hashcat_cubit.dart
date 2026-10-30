import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_ticker.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_ssid_candidates.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_live_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_panel_view.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/i_hashcat_service.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_output.dart';

/// Construye un [HashcatCubit] con la captura que abrió la feature.
///
/// Permite que el shell inyecte el `seed` sin acoplarse a las dependencias del
/// módulo: el composition root registra la implementación real.
typedef HashcatCubitFactory = HashcatCubit Function(HashcatLaunchData? seed);

/// Acción que puede reintentarse con [HashcatCubit.retry].
enum _HashcatFailure { load, start, resume, refresh, hashes, devices }

/// Coordina el asistente táctil, el borrador del job y su ejecución.
///
/// No habla con procesos, archivos ni Hive: todo pasa por [IHashcatService] y,
/// para las capturas, por [IHandshakeHistoryService].
final class HashcatCubit extends Cubit<HashcatState> {
  HashcatCubit({
    required IHashcatService service,
    HashcatLaunchData? seed,
    IHandshakeHistoryService? historyService,
    HashcatTimerFactory? timerFactory,
    Duration pollInterval = const Duration(seconds: 2),
    DateTime Function()? clock,
  }) : _service = service,
       _seed = seed,
       _historyService = historyService,
       _timerFactory = timerFactory ?? _periodicTicker,
       _pollInterval = pollInterval,
       _clock = clock ?? DateTime.now,
       super(const HashcatState.initial());

  final IHashcatService _service;
  final HashcatLaunchData? _seed;
  final IHandshakeHistoryService? _historyService;
  final HashcatTimerFactory _timerFactory;
  final Duration _pollInterval;
  final DateTime Function() _clock;

  HashcatTicker? _ticker;
  int _consecutiveStatusErrors = 0;
  String? _activeJobId;
  String? _lastResumeJobId;
  _HashcatFailure? _lastFailure;

  /// Carga capturas, diccionarios, dispositivos y el historial de trabajos.
  ///
  /// Cada fuente falla de forma aislada: un error de diccionarios o de
  /// dispositivos queda en su campo y no impide usar el resto del asistente.
  Future<void> load() async {
    if (isClosed) return;
    _lastFailure = null;
    _emit(
      state.copyWith(
        phase: HashcatPhase.loading,
        busy: true,
        error: null,
        notice: null,
        devicesLoading: true,
        wordlistsLoading: true,
        jobsLoading: true,
        devicesError: null,
        wordlistsError: null,
      ),
    );

    final history = await _collectSources();
    if (isClosed) return;
    final sources = history.sources;
    final selectedIndex = _initialHashIndex(sources);
    final selected = sources.isEmpty ? null : sources[selectedIndex];
    final base = state.copyWith(
      hashSources: sources,
      selectedHashIndex: selectedIndex,
      ssidCandidates: selected == null
          ? const <String>[]
          : _candidatesFor(selected),
      useSsidDictionary: false,
      selectedWordlistIndex: 0,
      selectedDeviceIndex: 0,
    );

    final responses = await Future.wait<Object?>([
      _service.listWordlists(
        ListHashcatWordlistsInput(ssids: _ssidsFor(sources)),
      ),
      _service.loadJobs(const LoadHashcatJobsInput()),
      _service.detectDevices(const DetectHashcatDevicesInput()),
    ]);
    if (isClosed) return;

    var next = base;
    var error = history.error;
    var candidates = next.ssidCandidates;

    switch (responses[0] as ListHashcatWordlistsOutput) {
      case HashcatWordlistsSuccess(:final catalog):
        next = next.copyWith(
          wordlists: catalog.wordlists,
          selectedWordlistIndex: 0,
          wordlistsLoading: false,
        );
        if (catalog.ssidCandidates.isNotEmpty) {
          candidates = catalog.ssidCandidates;
        }
      case HashcatWordlistsFailed(error: final failure):
        next = next.copyWith(wordlistsLoading: false, wordlistsError: failure);
        error ??= failure;
    }

    switch (responses[1] as LoadHashcatJobsOutput) {
      case HashcatJobsSuccess(:final jobs):
        next = next.copyWith(jobs: jobs, jobsLoading: false);
      case HashcatJobsFailed(error: final failure):
        next = next.copyWith(jobsLoading: false);
        error ??= failure;
    }

    switch (responses[2] as DetectHashcatDevicesOutput) {
      case HashcatDevicesSuccess(:final devices):
        next = next.copyWith(
          devices: devices,
          selectedDeviceIndex: 0,
          devicesLoading: false,
        );
      case HashcatDevicesFailed(error: final failure):
        next = next.copyWith(devicesLoading: false, devicesError: failure);
        error ??= failure;
    }

    _emit(
      next.copyWith(
        ssidCandidates: candidates,
        phase: HashcatPhase.idle,
        busy: false,
        error: error,
      ),
    );
    if (error != null) _lastFailure = _HashcatFailure.load;
  }

  /// Vuelve a detectar dispositivos sin reiniciar el asistente.
  ///
  /// Conserva `phase`, `step`, `job` y `draftConfig`: solo toca la lista de
  /// dispositivos y su estado de carga/error. Si el dispositivo elegido sigue
  /// presente (mismo backend e índice) se mantiene la selección; si no, se
  /// selecciona el primero.
  Future<void> refreshDevices() async {
    if (isClosed) return;
    final previous = state.selectedDevice;
    _emit(state.copyWith(devicesLoading: true, devicesError: null));

    final output = await _service.detectDevices(
      const DetectHashcatDevicesInput(),
    );
    if (isClosed) return;

    switch (output) {
      case HashcatDevicesSuccess(:final devices):
        var selectedIndex = 0;
        if (previous != null) {
          for (var index = 0; index < devices.length; index++) {
            final device = devices[index];
            if (device.backendName == previous.backendName &&
                device.deviceId == previous.deviceId) {
              selectedIndex = index;
              break;
            }
          }
        }
        _lastFailure = null;
        _emit(
          state.copyWith(
            devices: devices,
            selectedDeviceIndex: selectedIndex,
            devicesLoading: false,
            devicesError: null,
          ),
        );
      case HashcatDevicesFailed(:final error):
        _lastFailure = _HashcatFailure.devices;
        _emit(state.copyWith(devicesLoading: false, devicesError: error));
    }
  }

  void goToStep(HashcatWizardStep step) {
    _emit(state.copyWith(step: step, notice: null));
  }

  /// Cambia la vista de primer nivel sin tocar el asistente ni el job.
  ///
  /// Si la vista ya está activa no emite: evita rebuilds inútiles en la Pi.
  void setView(HashcatPanelView view) {
    if (state.view == view) return;
    _emit(state.copyWith(view: view, notice: null));
  }

  /// Avanza al siguiente paso. `review` es el último: solo [start] lo abandona.
  void nextStep() {
    final next = state.step.next;
    if (next == null) return;
    goToStep(next);
  }

  void previousStep() {
    final previous = state.step.previous;
    if (previous == null) return;
    goToStep(previous);
  }

  void selectHashSource(int index) {
    if (index < 0 || index >= state.hashSources.length) return;
    final source = state.hashSources[index];
    if (!source.isAvailable) return;
    if (index == state.selectedHashIndex) return;
    _emit(
      state.copyWith(
        selectedHashIndex: index,
        ssidCandidates: _candidatesFor(source),
        useSsidDictionary: false,
        selectedWordlistIndex: 0,
        notice: null,
      ),
    );
  }

  void selectDevice(int index) {
    if (index < 0 || index >= state.devices.length) return;
    _emit(state.copyWith(selectedDeviceIndex: index, notice: null));
  }

  void selectWordlist(int index) {
    if (index < 0 || index >= state.wordlists.length) return;
    _emit(state.copyWith(selectedWordlistIndex: index, notice: null));
  }

  void setUseSsidDictionary(bool enabled) {
    _emit(state.copyWith(useSsidDictionary: enabled, notice: null));
  }

  void toggleRule(String ruleId) {
    final ids = [...state.selectedRuleIds];
    if (!ids.remove(ruleId)) ids.add(ruleId);
    _emit(state.copyWith(selectedRuleIds: ids, rulesCustomized: true));
  }

  void applyProfile(HashcatEffortProfile profile) {
    _emit(
      state.copyWith(
        profile: profile,
        selectedRuleIds: state.rulesCustomized
            ? state.selectedRuleIds
            : profile.ruleIds,
      ),
    );
  }

  /// Vuelve a las reglas por defecto del perfil actual.
  ///
  /// A diferencia de [applyProfile], descarta los ajustes manuales: es la
  /// acción de "Restablecer reglas del perfil" del paso Reglas.
  void resetRulesToProfile() {
    _emit(
      state.copyWith(
        selectedRuleIds: state.profile.ruleIds,
        rulesCustomized: false,
      ),
    );
  }

  /// La captura con la que se abrió el asistente, si la hubo.
  HashcatLaunchData? get launchData => _seed;

  void setHashModeOverride(int? mode) {
    _emit(state.copyWith(hashModeOverride: mode));
  }

  void setAutoPause(bool enabled) {
    _emit(state.copyWith(autoPauseEnabled: enabled));
  }

  void setTempThreshold(int celsius) {
    _emit(state.copyWith(tempThresholdC: celsius));
  }

  void setForce(bool enabled) {
    _emit(state.copyWith(force: enabled));
  }

  /// Lanza el trabajo del borrador.
  ///
  /// Con el diccionario SSID primero materializa `candidates.txt`; el
  /// servicio genera el id definitivo del job y el repositorio completa las
  /// rutas de trabajo.
  Future<void> start() async {
    if (state.busy) return;
    if (!state.canStart) {
      final blockers = state.startBlockers;
      _emit(
        state.copyWith(
          notice: blockers.isEmpty
              ? 'El trabajo ya está en ejecución.'
              : blockers.first,
        ),
      );
      return;
    }
    // `canStart` ya garantiza captura, diccionario y dispositivo.
    final draft = state.draftConfig!;

    _emit(
      state.copyWith(
        phase: HashcatPhase.starting,
        busy: true,
        error: null,
        notice: null,
      ),
    );
    var config = draft;

    if (state.useSsidDictionary) {
      final write = await _service.writeSsidWordlist(
        WriteSsidWordlistInput(
          jobId: _ssidStagingJobId(),
          candidates: state.ssidCandidates,
        ),
      );
      if (isClosed) return;
      switch (write) {
        case HashcatWordlistWriteSuccess(:final path):
          config = config.copyWith(wordlistPath: path);
        case HashcatWordlistWriteFailed(:final error):
          _lastFailure = _HashcatFailure.start;
          _emit(
            state.copyWith(
              phase: HashcatPhase.failed,
              busy: false,
              error: error,
            ),
          );
          return;
      }
    }

    final output = await _service.startJob(
      StartHashcatJobInput(config: config),
    );
    if (isClosed) return;
    switch (output) {
      case HashcatStartSuccess(:final job):
        _lastFailure = null;
        _activeJobId = job.id;
        _consecutiveStatusErrors = 0;
        _emit(
          state.copyWith(
            job: job,
            phase: HashcatPhase.running,
            busy: false,
            error: null,
            notice: null,
            consoleLines: const [],
            consoleTruncated: false,
            nextLine: 0,
            progressDone: 0,
            progressTotal: 0,
            speedHps: null,
            etaSeconds: null,
            recoveredHashes: 0,
            totalHashes: 0,
            findings: const [],
            temperatureC: null,
            maxTemperatureC: 0,
            thermalLevel: HashcatThermalLevel.normal,
            pausedByThermal: false,
            thermalWarningShown: false,
          ),
        );
        _startPolling();
      case HashcatStartFailed(:final error):
        _lastFailure = _HashcatFailure.start;
        _emit(
          state.copyWith(phase: HashcatPhase.failed, busy: false, error: error),
        );
    }
  }

  /// Lee una vez el estado del job activo y actualiza progreso y temperatura.
  Future<void> refreshStatus() async {
    final job = state.job;
    if (job == null || !job.status.isActive) {
      _stopPolling();
      return;
    }

    final output = await _service.readStatus(
      ReadHashcatStatusInput(jobId: job.id, fromLine: state.nextLine),
    );
    if (isClosed) return;

    switch (output) {
      case HashcatStatusSuccess(:final status, :final temperatureC):
        _consecutiveStatusErrors = 0;
        _lastFailure = null;
        await _applyStatus(job, status, temperatureC);
      case HashcatStatusFailed(:final error):
        _consecutiveStatusErrors++;
        _lastFailure = _HashcatFailure.refresh;
        final stopped = _consecutiveStatusErrors >= 3;
        if (stopped) _stopPolling();
        _emit(
          state.copyWith(
            error: error,
            notice: stopped
                ? 'No se pudo leer el estado del trabajo.'
                : state.notice,
          ),
        );
    }
  }

  Future<void> _applyStatus(
    HashcatJob job,
    HashcatLiveStatus status,
    double? temperatureC,
  ) async {
    final snapshot = status.snapshot;
    var lines = [...state.consoleLines, ...status.lines];
    var truncated = state.consoleTruncated || status.truncated;
    if (lines.length > HashcatState.maxConsoleLines) {
      lines = lines.sublist(lines.length - HashcatState.maxConsoleLines);
      truncated = true;
    }

    final maxTemperature = temperatureC == null
        ? state.maxTemperatureC
        : math.max(state.maxTemperatureC, temperatureC);
    final policy = HashcatThermalPolicy(
      autoPauseEnabled: job.autoPauseEnabled,
      pauseCelsius: job.tempThresholdC.toDouble(),
    );
    var updatedJob = job.copyWith(
      status: status.status,
      exitCode: status.exitCode,
      findings: status.findings,
      progressDone: snapshot?.progressDone ?? state.progressDone,
      progressTotal: snapshot?.progressTotal ?? state.progressTotal,
      recoveredHashes: snapshot?.recoveredHashes ?? state.recoveredHashes,
      totalHashes: snapshot?.totalHashes ?? state.totalHashes,
    );
    if (maxTemperature > 0) {
      updatedJob = updatedJob.copyWith(maxTemperatureC: maxTemperature);
    }

    var next = state.copyWith(
      // Una lectura correcta recupera el poll: el error/aviso de un fallo
      // anterior ya no aplica (el estado `failed` lo vuelve a fijar abajo).
      error: null,
      notice: null,
      consoleLines: lines,
      consoleTruncated: truncated,
      nextLine: status.nextLine,
      job: updatedJob,
      progressDone: updatedJob.progressDone,
      progressTotal: updatedJob.progressTotal,
      recoveredHashes: updatedJob.recoveredHashes,
      totalHashes: updatedJob.totalHashes,
      findings: status.findings,
      speedHps: snapshot == null ? state.speedHps : snapshot.speedHps,
      etaSeconds: snapshot == null ? state.etaSeconds : snapshot.etaSeconds,
      temperatureC: temperatureC,
      maxTemperatureC: maxTemperature,
      thermalLevel: temperatureC == null
          ? state.thermalLevel
          : policy.levelFor(temperatureC),
      thermalWarningShown:
          state.thermalWarningShown ||
          (temperatureC != null && temperatureC >= 75),
    );

    final paused =
        status.status == HashcatJobStatus.paused ||
        status.status == HashcatJobStatus.pausedThermal;
    if (paused || status.status.isTerminal) {
      _stopPolling();
      _emit(
        next.copyWith(
          phase: paused
              ? HashcatPhase.paused
              : status.status == HashcatJobStatus.failed
              ? HashcatPhase.failed
              : HashcatPhase.finished,
          error: status.status == HashcatJobStatus.failed
              ? _failureFor(job)
              : next.error,
          pausedByThermal:
              status.status == HashcatJobStatus.pausedThermal ||
              next.pausedByThermal,
        ),
      );
      await _reloadJobs();
      return;
    }

    _emit(next);

    final shouldAutoPause =
        job.autoPauseEnabled &&
        policy.shouldPause(temperatureC) &&
        !next.pausedByThermal &&
        status.status == HashcatJobStatus.running;
    if (!shouldAutoPause) return;

    final control = await _service.controlJob(
      ControlHashcatJobInput(
        jobId: job.id,
        action: HashcatJobControlAction.pause,
      ),
    );
    if (isClosed) return;
    switch (control) {
      case HashcatControlSuccess():
        _stopPolling();
        _emit(
          next.copyWith(
            job: updatedJob.copyWith(status: HashcatJobStatus.paused),
            phase: HashcatPhase.paused,
            pausedByThermal: true,
            notice: 'Pausado por temperatura',
          ),
        );
      case HashcatControlFailed(:final error):
        _emit(next.copyWith(error: error));
    }
  }

  /// Pausa el run activo (SIGSTOP) y detiene el poll.
  Future<void> pause() async {
    final job = state.job;
    if (job == null || state.phase != HashcatPhase.running) return;
    final output = await _service.controlJob(
      ControlHashcatJobInput(
        jobId: job.id,
        action: HashcatJobControlAction.pause,
      ),
    );
    if (isClosed) return;
    switch (output) {
      case HashcatControlSuccess():
        _stopPolling();
        _emit(
          state.copyWith(
            job: job.copyWith(status: HashcatJobStatus.paused),
            phase: HashcatPhase.paused,
            pausedByThermal: false,
            error: null,
            notice: null,
          ),
        );
      case HashcatControlFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  /// Reanuda manualmente y rearma la auto-pausa térmica.
  Future<void> resume() async {
    final job = state.job;
    if (job == null) return;
    final output = await _service.controlJob(
      ControlHashcatJobInput(
        jobId: job.id,
        action: HashcatJobControlAction.resume,
      ),
    );
    if (isClosed) return;
    switch (output) {
      case HashcatControlSuccess():
        _consecutiveStatusErrors = 0;
        _emit(
          state.copyWith(
            job: job.copyWith(status: HashcatJobStatus.running),
            phase: HashcatPhase.running,
            pausedByThermal: false,
            error: null,
            notice: null,
          ),
        );
        _startPolling();
      case HashcatControlFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  /// Detiene el run activo y lo deja en estado terminal.
  Future<void> stop() async {
    final job = state.job;
    if (job == null) return;
    final output = await _service.controlJob(
      ControlHashcatJobInput(
        jobId: job.id,
        action: HashcatJobControlAction.stop,
      ),
    );
    if (isClosed) return;
    switch (output) {
      case HashcatControlSuccess():
        _stopPolling();
        _emit(
          state.copyWith(
            job: job.copyWith(status: HashcatJobStatus.stopped),
            phase: HashcatPhase.finished,
            pausedByThermal: false,
            error: null,
            notice: null,
          ),
        );
      case HashcatControlFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  /// Reanuda un job persistido con el restore nativo de hashcat.
  Future<void> resumeJob(String jobId) async {
    _lastResumeJobId = jobId;
    final output = await _service.restoreJob(
      RestoreHashcatJobInput(jobId: jobId),
    );
    if (isClosed) return;
    switch (output) {
      case HashcatRestoreSuccess(:final job):
        _lastFailure = null;
        _activeJobId = job.id;
        _consecutiveStatusErrors = 0;
        _emit(
          state.copyWith(
            job: job,
            phase: HashcatPhase.running,
            busy: false,
            error: null,
            notice: null,
            consoleLines: const [],
            consoleTruncated: false,
            nextLine: 0,
            progressDone: job.progressDone,
            progressTotal: job.progressTotal,
            speedHps: null,
            etaSeconds: null,
            recoveredHashes: job.recoveredHashes,
            totalHashes: job.totalHashes,
            findings: job.findings,
            temperatureC: null,
            maxTemperatureC: job.maxTemperatureC ?? 0,
            thermalLevel: HashcatThermalLevel.normal,
            pausedByThermal: false,
          ),
        );
        _startPolling();
      case HashcatRestoreFailed(:final error):
        _lastFailure = _HashcatFailure.resume;
        _emit(state.copyWith(error: error, notice: 'No se pudo reanudar'));
    }
  }

  /// Borra un job. Si era el visible, el asistente vuelve a [idle].
  Future<void> deleteJob(String jobId) async {
    final output = await _service.deleteJob(
      DeleteHashcatJobInput(jobId: jobId),
    );
    if (isClosed) return;
    switch (output) {
      case HashcatDeleteSuccess():
        if (state.job?.id == jobId || _activeJobId == jobId) {
          _stopPolling();
          _activeJobId = null;
          _emit(
            state.copyWith(
              job: null,
              phase: HashcatPhase.idle,
              consoleLines: const [],
              consoleTruncated: false,
              nextLine: 0,
              progressDone: 0,
              progressTotal: 0,
              speedHps: null,
              etaSeconds: null,
              recoveredHashes: 0,
              totalHashes: 0,
              findings: const [],
              temperatureC: null,
              maxTemperatureC: 0,
              thermalLevel: HashcatThermalLevel.normal,
              pausedByThermal: false,
              thermalWarningShown: false,
              error: null,
              notice: null,
            ),
          );
        }
        await refreshJobs();
      case HashcatDeleteFailed(:final error):
        _emit(state.copyWith(error: error));
    }
  }

  /// Recarga el historial de trabajos en el orden que decide el servicio.
  ///
  /// Un refresco correcto descarta el error previo de operaciones de historial;
  /// el fallo de un job en ejecución se conserva porque [refreshStatus] usa
  /// [_reloadJobs], no este método.
  Future<void> refreshJobs() => _loadJobs(clearErrorOnSuccess: true);

  /// Recarga el historial conservando el error del job activo.
  Future<void> _reloadJobs() => _loadJobs(clearErrorOnSuccess: false);

  Future<void> _loadJobs({required bool clearErrorOnSuccess}) async {
    if (isClosed) return;
    _emit(state.copyWith(jobsLoading: true));
    final output = await _service.loadJobs(const LoadHashcatJobsInput());
    if (isClosed) return;
    switch (output) {
      case HashcatJobsSuccess(:final jobs):
        _emit(
          state.copyWith(
            jobs: jobs,
            jobsLoading: false,
            error: clearErrorOnSuccess ? null : state.error,
          ),
        );
      case HashcatJobsFailed(:final error):
        _emit(state.copyWith(jobsLoading: false, error: error));
    }
  }

  /// Refresca capturas y trabajos para la vista "Hashes" sin tocar el asistente.
  ///
  /// Conserva `step`, `phase`, `job`, `draftConfig`, candidatos SSID y consola.
  /// Si el historial de handshakes falla, mantiene las fuentes previas y sigue
  /// con los jobs; los errores de ambas fuentes se combinan en [HashcatState.error].
  Future<void> refreshHashes() async {
    if (isClosed) return;
    _emit(state.copyWith(jobsLoading: true));

    final history = await _collectSources();
    if (isClosed) return;
    // Un fallo del historial no descarta lo que ya se había cargado.
    final sources = history.error != null && state.hashSources.isNotEmpty
        ? state.hashSources
        : history.sources;

    var selectedIndex = state.selectedHashIndex;
    final selectedPath = state.selectedHash?.hashPath?.trim();
    if (selectedPath != null && selectedPath.isNotEmpty) {
      for (var index = 0; index < sources.length; index++) {
        if (sources[index].hashPath?.trim() == selectedPath) {
          selectedIndex = index;
          break;
        }
      }
    }
    if (sources.isEmpty) {
      selectedIndex = 0;
    } else if (selectedIndex >= sources.length) {
      selectedIndex = sources.length - 1;
    }

    final output = await _service.loadJobs(const LoadHashcatJobsInput());
    if (isClosed) return;

    var next = state.copyWith(
      hashSources: sources,
      selectedHashIndex: selectedIndex,
    );
    var error = history.error;
    switch (output) {
      case HashcatJobsSuccess(:final jobs):
        next = next.copyWith(jobs: jobs, jobsLoading: false);
      case HashcatJobsFailed(error: final failure):
        next = next.copyWith(jobsLoading: false);
        error ??= failure;
    }

    _emit(next.copyWith(error: error));
    if (error != null) _lastFailure = _HashcatFailure.hashes;
  }

  /// Reintenta la última acción fallida.
  Future<void> retry() async {
    switch (_lastFailure) {
      case _HashcatFailure.load:
        await load();
      case _HashcatFailure.start:
        await start();
      case _HashcatFailure.resume:
        final jobId = _lastResumeJobId;
        if (jobId != null) await resumeJob(jobId);
      case _HashcatFailure.refresh:
        await refreshStatus();
      case _HashcatFailure.hashes:
        await refreshHashes();
      case _HashcatFailure.devices:
        await refreshDevices();
      case null:
        break;
    }
  }

  /// Muestra el detalle de un job del historial sin iniciar el poll.
  void selectJob(String jobId) {
    if (jobId == _activeJobId) return;
    if (state.job?.id == jobId) return;
    HashcatJob? selected;
    for (final job in state.jobs) {
      if (job.id == jobId) {
        selected = job;
        break;
      }
    }
    if (selected == null) return;
    _stopPolling();
    _emit(
      state.copyWith(
        job: selected,
        phase: _phaseFor(selected.status),
        consoleLines: const [],
        consoleTruncated: false,
        nextLine: 0,
        progressDone: selected.progressDone,
        progressTotal: selected.progressTotal,
        speedHps: null,
        etaSeconds: null,
        recoveredHashes: selected.recoveredHashes,
        totalHashes: selected.totalHashes,
        findings: selected.findings,
        temperatureC: null,
        maxTemperatureC: selected.maxTemperatureC ?? 0,
        thermalLevel: HashcatThermalLevel.normal,
        pausedByThermal: false,
        error: null,
        notice: null,
      ),
    );
  }

  /// Cancela el poll al cerrar el componente.
  ///
  /// Nunca detiene el job: el repositorio mantiene el proceso vivo aunque se
  /// cambie de feature, y el operador lo reencuentra en el historial.
  @override
  Future<void> close() {
    _stopPolling();
    return super.close();
  }

  void _startPolling() {
    _stopPolling();
    _ticker = _timerFactory(_pollInterval, () => unawaited(refreshStatus()));
  }

  void _stopPolling() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _emit(HashcatState next) {
    if (isClosed || next == state) return;
    emit(next);
  }

  Future<_SourceCollection> _collectSources() async {
    final sources = <HashcatHashSource>[];
    final seenPaths = <String>{};
    final seed = _seed;
    if (seed != null) {
      sources.add(_seedSource(seed));
      final path = seed.hashPath?.trim();
      if (path != null && path.isNotEmpty) seenPaths.add(path);
    }

    AppError? error;
    final history = _historyService;
    if (history != null) {
      final output = await history.load(const GetHandshakeHistoryInput());
      if (isClosed) return _SourceCollection(sources, error);
      switch (output) {
        case GetHandshakeHistorySuccess(:final records):
          for (final record in records) {
            final path = record.hashPath?.trim();
            if (path != null && path.isNotEmpty && !seenPaths.add(path)) {
              continue;
            }
            sources.add(_recordSource(record));
          }
        case GetHandshakeHistoryFailed(error: final failure):
          error = failure;
      }
    }
    return _SourceCollection(sources, error);
  }

  HashcatHashSource _seedSource(HashcatLaunchData seed) {
    final label = seed.targetLabel.trim().isEmpty
        ? 'Captura'
        : seed.targetLabel.trim();
    final bssid = seed.networks.isEmpty
        ? null
        : seed.networks.first.bssid.trim();
    return HashcatHashSource(
      id: 'launch',
      label: label,
      subtitle: _subtitle(bssid, null, seed.hashCount),
      hashPath: seed.hashPath,
      hashCount: seed.hashCount,
      ssid: label == 'Captura' ? null : label,
      networks: seed.networks,
      captureAt: seed.captureAt,
    );
  }

  HashcatHashSource _recordSource(HandshakeRecord record) {
    final ssid = record.targetSsid?.trim();
    final bssid = record.targetBssid?.trim();
    final label = ssid != null && ssid.isNotEmpty
        ? ssid
        : bssid != null && bssid.isNotEmpty
        ? bssid
        : 'Captura';
    return HashcatHashSource(
      id: record.id,
      label: label,
      subtitle: _subtitle(bssid, record.channel, record.hashCount),
      hashPath: record.hashPath,
      hashCount: record.hashCount,
      ssid: ssid == null || ssid.isEmpty ? null : ssid,
      networks: record.networks,
      bssid: bssid,
      captureAt: record.finishedAt,
      channel: record.channel,
    );
  }

  String _subtitle(String? bssid, int? channel, int hashCount) {
    final parts = <String>[
      if (bssid != null && bssid.isNotEmpty) bssid,
      if (channel != null) 'canal $channel',
      '$hashCount hashes',
    ];
    return parts.join(' · ');
  }

  int _initialHashIndex(List<HashcatHashSource> sources) {
    for (var index = 0; index < sources.length; index++) {
      if (sources[index].id == 'launch' && sources[index].isAvailable) {
        return index;
      }
    }
    for (var index = 0; index < sources.length; index++) {
      if (sources[index].isAvailable) return index;
    }
    return 0;
  }

  List<String> _candidatesFor(HashcatHashSource source) {
    return HashcatSsidCandidates.generate(_ssidsFor([source]));
  }

  List<String> _ssidsFor(Iterable<HashcatHashSource> sources) {
    final seen = <String>{};
    final ssids = <String>[];
    void add(String? raw) {
      final value = raw?.trim();
      if (value == null || value.isEmpty) return;
      if (seen.add(value)) ssids.add(value);
    }

    for (final source in sources) {
      add(source.ssid);
      for (final network in source.networks) {
        add(network.ssid);
      }
    }
    return ssids;
  }

  String _ssidStagingJobId() => 'ssid_${_clock().millisecondsSinceEpoch}';

  AppError _failureFor(HashcatJob job) {
    final details = job.error;
    return details == null
        ? const CouldNotExecute('hashcat_job_failed')
        : CouldNotExecute('hashcat_job_failed', details: details);
  }

  HashcatPhase _phaseFor(HashcatJobStatus status) {
    return switch (status) {
      HashcatJobStatus.queued => HashcatPhase.idle,
      HashcatJobStatus.running => HashcatPhase.paused,
      HashcatJobStatus.paused ||
      HashcatJobStatus.pausedThermal => HashcatPhase.paused,
      HashcatJobStatus.completed ||
      HashcatJobStatus.exhausted ||
      HashcatJobStatus.stopped => HashcatPhase.finished,
      HashcatJobStatus.failed => HashcatPhase.failed,
    };
  }
}

/// Fuentes recolectadas y, si falló, el error del historial de handshakes.
final class _SourceCollection {
  const _SourceCollection(this.sources, this.error);

  final List<HashcatHashSource> sources;
  final AppError? error;
}

HashcatTicker _periodicTicker(Duration interval, void Function() onTick) =>
    PeriodicHashcatTicker(interval, onTick);
