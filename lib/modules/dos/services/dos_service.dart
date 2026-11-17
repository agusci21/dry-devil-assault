import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_manager.dart';
import 'package:dry_devil/integrations/wireless/query/enable_monitor_mode_query.dart';
import 'package:dry_devil/integrations/wireless/query/restore_monitor_mode_query.dart';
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
///
/// Wireless runs borrow a monitor lease from `IMonitorModeManager`; the
/// supervisor's finalize callback restores it exactly once.
final class DosService implements IDosService {
  DosService({
    required IDosRepository repository,
    required IDosHistoryRepository historyRepository,
    required DosTechniqueCatalog catalog,
    required DosProcessSupervisor supervisor,
    required IMonitorModeManager monitorModeManager,
    IAppLogger? logger,
  }) : _repository = repository,
       _historyRepository = historyRepository,
       _catalog = catalog,
       _supervisor = supervisor,
       _monitorModeManager = monitorModeManager,
       _logger = logger ?? const NoopAppLogger();

  static const int _defaultDurationSeconds = 30;
  static const int _minDurationSeconds = 1;
  static const int _maxDurationSeconds = 86400;
  static const String _monitorEnableFailedCode = 'dos_monitor_enable_failed';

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
  final IMonitorModeManager _monitorModeManager;
  final IAppLogger _logger;

  /// Lease created for the running wireless session, if any. Only one run is
  /// active at a time, so a single lease is enough.
  MonitorModeLease? _monitorLease;

  /// Single in-flight restoration; reused by every caller so the adapter is
  /// restored exactly once per lease.
  Future<void>? _monitorRestore;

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

    final duration = config.intParam('duration') ?? _defaultDurationSeconds;
    if (duration < _minDurationSeconds || duration > _maxDurationSeconds) {
      return const StartDosAttackFailed(
        InvalidOperation('dos_invalid_duration'),
      );
    }

    if (spec.requires(DosRequirement.interface)) {
      final requestedInterface = config.stringParam('interface');
      if (requestedInterface == null &&
          spec.requires(DosRequirement.monitorMode)) {
        return const StartDosAttackFailed(
          InvalidOperation('dos_invalid_interface'),
        );
      }
      // A monitor-mode/wireless technique picks a wireless interface; the
      // monitor interface itself is created (or reused) by the monitor
      // manager. Validating against the generic interface list would accept a
      // wired NIC such as eth0, so only managed (switchable) WiFi interfaces
      // and interfaces already in monitor mode are valid here.
      final requiresWireless =
          spec.family == DosFamily.wireless ||
          spec.requires(DosRequirement.monitorMode);
      final availableInterfaces = requiresWireless
          ? capabilities.wirelessInterfaceOptions
          : capabilities.interfaces;
      if (requestedInterface != null &&
          !availableInterfaces.contains(requestedInterface)) {
        return const StartDosAttackFailed(
          InvalidOperation('dos_invalid_interface'),
        );
      }
    }

    // Wireless runs need monitor mode before argv is built. The lease is kept
    // in the service and torn down by the single restoration path.
    var effectiveConfig = config;
    if (spec.family == DosFamily.wireless) {
      final monitor = await _enableMonitor(config);
      switch (monitor) {
        case Success(:final value):
          effectiveConfig = config.copyWith(
            params: <String, Object?>{
              ...config.params,
              'interface': value.monitorInterface,
            },
          );
        case Failure(:final error):
          return StartDosAttackFailed(error);
      }
    }

    final built = _catalog.builderFor(spec).build(effectiveConfig);
    final List<String> argv;
    switch (built) {
      case Success(:final value):
        argv = value;
      case Failure(:final error):
        return _abortStart(error);
    }

    final sessionId = 'dos-${DateTime.now().microsecondsSinceEpoch}';
    final started = await _supervisor.start(
      sessionId: sessionId,
      config: effectiveConfig,
      argv: argv,
      limit: Duration(seconds: duration),
      onFinished: _finalizeRun,
    );
    switch (started) {
      case Success(:final value):
        return StartDosAttackSuccess(value);
      case Failure(:final error):
        return _abortStart(error);
    }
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

  /// Recovers a lease left by a previous crash and enables monitor mode on the
  /// managed interface selected for this run, keeping the lease for the single
  /// restoration path.
  Future<Result<MonitorModeLease>> _enableMonitor(DosRunConfig config) async {
    final baseInterface = config.stringParam('interface');
    if (baseInterface == null) {
      return const Failure<MonitorModeLease>(
        InvalidOperation('dos_invalid_interface'),
      );
    }

    // A previous finalize may still be restoring; never toggle the adapter
    // twice at the same time. `_monitorRestore` is reset for the new lease.
    final pendingRestore = _monitorRestore;
    if (pendingRestore != null) await pendingRestore;
    _monitorRestore = null;

    final recovered = await _monitorModeManager.recoverStaleLease();
    if (recovered case Failure(:final error)) {
      _logger.warning(
        'dos.monitor_recover_failed',
        'No se pudo restaurar el modo monitor de una corrida anterior.',
        data: <String, Object?>{'errorCode': error.code},
      );
    }

    final enabled = await _monitorModeManager.enable(
      EnableMonitorModeQuery(interfaceName: baseInterface),
    );
    switch (enabled) {
      case Success(:final value):
        _monitorLease = value;
        return Success<MonitorModeLease>(value);
      case Failure(:final error):
        _logger.warning(
          'dos.monitor_enable_failed',
          'No se pudo activar el modo monitor en la interfaz.',
          data: <String, Object?>{
            'baseInterface': baseInterface,
            'errorCode': error.code,
          },
        );
        return Failure<MonitorModeLease>(
          CouldNotExecute(_monitorEnableFailedCode, details: error.code),
        );
    }
  }

  /// A run that never reached the supervisor must not leave the adapter in
  /// monitor mode. Restoration is best-effort and the original error wins.
  Future<StartDosAttackOutput> _abortStart(AppError error) async {
    await _restoreMonitor();
    return StartDosAttackFailed(error);
  }

  /// Single, idempotent restoration shared by start aborts and the
  /// supervisor's finalize callback. Repeated calls reuse the same future.
  Future<void> _restoreMonitor() {
    final lease = _monitorLease;
    if (lease == null) return Future<void>.value();

    final existing = _monitorRestore;
    if (existing != null) return existing;

    final future = _performRestore(lease);
    _monitorRestore = future;
    return future;
  }

  Future<void> _performRestore(MonitorModeLease lease) async {
    try {
      // A monitor this manager did not create is never torn down.
      if (!lease.owned) return;

      final result = await _monitorModeManager.restore(
        RestoreMonitorModeQuery.fromLease(lease),
      );
      switch (result) {
        case Success(:final value):
          if (!value.isComplete) {
            _logRestoreFailed(lease, details: value.failures.join('; '));
          }
        case Failure(:final error):
          _logRestoreFailed(lease, errorCode: error.code);
      }
    } on Object catch (error) {
      _logRestoreFailed(lease, details: '$error');
    } finally {
      if (identical(_monitorLease, lease)) {
        _monitorLease = null;
      }
    }
  }

  void _logRestoreFailed(
    MonitorModeLease lease, {
    String? errorCode,
    String? details,
  }) {
    _logger.warning(
      'dos.monitor_restore_failed',
      'No se pudo restaurar la interfaz al modo gestionado.',
      data: <String, Object?>{
        'baseInterface': lease.baseInterface,
        'monitorInterface': lease.monitorInterface,
        'owned': lease.owned,
        'errorCode': ?errorCode,
        'details': ?details,
      },
    );
  }

  /// Supervisor finalize callback: restores the lease exactly once and then
  /// records the run. A restore failure is logged, never escalated.
  Future<void> _finalizeRun(
    DosSession session,
    DosSessionFinished event,
  ) async {
    await _restoreMonitor();
    await _persistRun(session, event);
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
