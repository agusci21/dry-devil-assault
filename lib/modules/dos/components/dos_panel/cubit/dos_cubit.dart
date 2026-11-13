import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';

/// Drives the DoS wizard, the confirmation and the live execution console.
final class DosCubit extends Cubit<DosState> {
  DosCubit({required IDosService service, required DosTechniqueCatalog catalog})
    : _service = service,
      _catalog = catalog,
      super(const DosState.initial());

  /// Keeps the console bounded on the 512 MB target.
  static const int maxLogLines = 2000;

  final IDosService _service;
  final DosTechniqueCatalog _catalog;

  StreamSubscription<DosSessionEvent>? _eventSubscription;
  Timer? _elapsedTimer;
  DateTime? _startedAt;
  bool _initialized = false;

  /// Loads capabilities once, then subscribes to the live session events.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    final output = await _service.checkCapabilities(
      const CheckDosCapabilitiesInput(),
    );
    if (isClosed) return;
    switch (output) {
      case CheckDosCapabilitiesSuccess(:final capabilities):
        emit(
          state.copyWith(
            capabilities: capabilities,
            phase: DosPhase.selectingFamily,
            error: null,
          ),
        );
        _subscribe();
        unawaited(_loadHistoryQuietly());
      case CheckDosCapabilitiesFailed(:final error):
        emit(state.copyWith(phase: DosPhase.failed, error: error));
    }
  }

  void selectFamily(DosFamily family) {
    if (state.phase == DosPhase.running) return;
    emit(
      state.copyWith(
        family: family,
        technique: null,
        target: '',
        params: const {},
        phase: DosPhase.selectingTechnique,
        error: null,
        highRiskAcknowledged: false,
      ),
    );
  }

  void selectTechnique(DosTechniqueSpec technique) {
    if (state.phase == DosPhase.running) return;
    final spec = _catalog.byId(technique.id) ?? technique;
    emit(
      state.copyWith(
        family: spec.family,
        technique: spec,
        target: _defaultTarget(spec.family),
        params: _initialParams(spec),
        phase: DosPhase.configuringTarget,
        error: null,
        highRiskAcknowledged: false,
      ),
    );
  }

  void next() {
    switch (state.phase) {
      case DosPhase.selectingFamily:
        if (state.family == null) return;
        emit(state.copyWith(phase: DosPhase.selectingTechnique, error: null));
      case DosPhase.selectingTechnique:
        if (state.technique == null) return;
        emit(state.copyWith(phase: DosPhase.configuringTarget, error: null));
      case DosPhase.configuringTarget:
        emit(state.copyWith(phase: DosPhase.configuringParams, error: null));
      case DosPhase.configuringParams:
        emit(state.copyWith(phase: DosPhase.confirming, error: null));
      case DosPhase.loadingCapabilities ||
          DosPhase.confirming ||
          DosPhase.running ||
          DosPhase.finished ||
          DosPhase.failed:
        return;
    }
  }

  void back() {
    switch (state.phase) {
      case DosPhase.selectingTechnique:
        emit(
          state.copyWith(
            phase: DosPhase.selectingFamily,
            technique: null,
            error: null,
          ),
        );
      case DosPhase.configuringTarget:
        emit(state.copyWith(phase: DosPhase.selectingTechnique, error: null));
      case DosPhase.configuringParams:
        emit(state.copyWith(phase: DosPhase.configuringTarget, error: null));
      case DosPhase.confirming:
        emit(state.copyWith(phase: DosPhase.configuringParams, error: null));
      case DosPhase.loadingCapabilities ||
          DosPhase.selectingFamily ||
          DosPhase.running ||
          DosPhase.finished ||
          DosPhase.failed:
        return;
    }
  }

  void updateTarget(String target) {
    if (state.phase != DosPhase.configuringTarget &&
        state.phase != DosPhase.configuringParams &&
        state.phase != DosPhase.confirming) {
      return;
    }
    emit(state.copyWith(target: target, error: null));
  }

  void updateParam(String name, Object? value) {
    if (state.phase != DosPhase.configuringTarget &&
        state.phase != DosPhase.configuringParams &&
        state.phase != DosPhase.confirming) {
      return;
    }
    final params = <String, Object?>{...state.params, name: value};
    emit(state.copyWith(params: params, error: null));
  }

  void setHighRiskAcknowledged(bool value) {
    if (state.phase == DosPhase.running) return;
    emit(state.copyWith(highRiskAcknowledged: value));
  }

  /// Starts the configured run after the explicit confirmation step.
  Future<void> start() async {
    if (isClosed || state.isStarting || state.phase != DosPhase.confirming) {
      return;
    }
    if (state.technique == null) return;
    if (state.isHighRisk && !state.highRiskAcknowledged) {
      emit(
        state.copyWith(
          error: const InvalidOperation('dos_high_risk_unacknowledged'),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        isStarting: true,
        error: null,
        logs: const [],
        outcome: DosOutcome.none,
        exitCode: null,
        elapsedSeconds: 0,
      ),
    );
    final output = await _service.start(
      StartDosAttackInput(config: state.config, confirmed: true),
    );
    if (isClosed) return;
    switch (output) {
      case StartDosAttackSuccess(:final session):
        _startedAt = session.startedAt;
        _startElapsedTimer();
        emit(
          state.copyWith(
            phase: DosPhase.running,
            isStarting: false,
            isStopping: false,
            error: null,
            sessionId: session.id,
            pid: session.pid,
            outcome: DosOutcome.none,
            exitCode: null,
            elapsedSeconds: 0,
          ),
        );
      case StartDosAttackFailed(:final error):
        emit(
          state.copyWith(
            phase: DosPhase.confirming,
            isStarting: false,
            error: error,
          ),
        );
    }
  }

  /// Requests a stop; [DosPhase.finished] arrives with the finished event.
  Future<void> stop() async {
    if (isClosed || state.isStopping || state.phase != DosPhase.running) return;
    emit(state.copyWith(isStopping: true, error: null));
    final output = await _service.stop(
      StopDosAttackInput(sessionId: state.sessionId),
    );
    if (isClosed) return;
    switch (output) {
      case StopDosAttackSuccess():
        return;
      case StopDosAttackFailed(:final error):
        emit(state.copyWith(isStopping: false, error: error));
    }
  }

  /// Returns to the family step, clearing the current selection and session.
  Future<void> reset() async {
    _cancelElapsedTimer();
    _startedAt = null;
    emit(
      const DosState.initial().copyWith(
        phase: DosPhase.selectingFamily,
        capabilities: state.capabilities,
        history: state.history,
      ),
    );
    await loadHistory();
  }

  Future<void> loadHistory() async {
    final records = await _service.history(limit: 20);
    if (isClosed) return;
    emit(state.copyWith(history: records));
  }

  /// Loads the history without blocking the wizard if the backend fails.
  Future<void> _loadHistoryQuietly() async {
    try {
      await loadHistory();
    } on Object {
      // History is optional; a failure must not block the wizard.
    }
  }

  void _subscribe() {
    _eventSubscription?.cancel();
    _eventSubscription = _service.events.listen(_onEvent);
  }

  void _onEvent(DosSessionEvent event) {
    if (isClosed) return;
    switch (event) {
      case DosSessionStarted(:final sessionId, :final pid):
        emit(state.copyWith(sessionId: sessionId, pid: pid));
      case DosSessionLog(:final text, :final isError):
        final logs = [...state.logs, DosLogLine(text, isError: isError)];
        if (logs.length > maxLogLines) {
          logs.removeRange(0, logs.length - maxLogLines);
        }
        emit(state.copyWith(logs: logs));
      case DosSessionFinished(
        :final outcome,
        :final exitCode,
        :final finishedAt,
      ):
        _cancelElapsedTimer();
        final startedAt = _startedAt;
        _startedAt = null;
        final elapsed = startedAt == null
            ? state.elapsedSeconds
            : finishedAt.difference(startedAt).inSeconds;
        emit(
          state.copyWith(
            phase: DosPhase.finished,
            outcome: outcome,
            exitCode: exitCode,
            isStarting: false,
            isStopping: false,
            elapsedSeconds: elapsed < 0 ? state.elapsedSeconds : elapsed,
          ),
        );
        unawaited(loadHistory());
    }
  }

  void _startElapsedTimer() {
    _cancelElapsedTimer();
    _elapsedTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _tickElapsed(),
    );
  }

  void _tickElapsed() {
    if (isClosed || state.phase != DosPhase.running) return;
    final startedAt = _startedAt;
    if (startedAt == null) return;
    final seconds = DateTime.now().difference(startedAt).inSeconds;
    emit(state.copyWith(elapsedSeconds: seconds < 0 ? 0 : seconds));
  }

  void _cancelElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  String _defaultTarget(DosFamily family) {
    return switch (family) {
      DosFamily.transport ||
      DosFamily.application ||
      DosFamily.resource => '127.0.0.1',
      DosFamily.amplification => '192.168.1.1',
      DosFamily.wireless => '',
    };
  }

  Map<String, Object?> _initialParams(DosTechniqueSpec spec) {
    final values = <String, Object?>{};
    for (final param in spec.params) {
      if (param.defaultValue != null) {
        values[param.name] = param.defaultValue;
      }
    }
    if (spec.param('port') != null) {
      values.putIfAbsent('port', () => _defaultPort(spec));
    }
    if (spec.param('path') != null) {
      values.putIfAbsent('path', () => '/');
    }
    if (spec.param('interface') != null) {
      values['interface'] = _defaultInterface(spec);
    }
    final bssidParam = spec.param('bssid');
    if (bssidParam != null) {
      values.putIfAbsent(
        'bssid',
        () => bssidParam.required ? '02:00:00:00:00:01' : '',
      );
    }
    if (spec.param('client') != null) {
      values.putIfAbsent('client', () => '');
    }
    if (spec.param('spoofSource') != null) {
      values.putIfAbsent('spoofSource', () => '192.168.1.10');
    }
    return values;
  }

  String _defaultInterface(DosTechniqueSpec spec) {
    final capabilities = state.capabilities;
    final candidates = spec.requires(DosRequirement.monitorMode)
        ? capabilities?.monitorInterfaces ?? const <String>[]
        : capabilities?.interfaces ?? const <String>[];
    return candidates.isEmpty ? '' : candidates.first;
  }

  int _defaultPort(DosTechniqueSpec spec) {
    return switch (spec.id) {
      'udp_flood' || 'dns_amplification' => 53,
      'ntp_amplification' => 123,
      'memcached_amplification' => 11211,
      _ => 80,
    };
  }

  @override
  Future<void> close() async {
    _cancelElapsedTimer();
    _startedAt = null;
    final subscription = _eventSubscription;
    _eventSubscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }
    if (state.phase == DosPhase.running) {
      unawaited(_service.stop(StopDosAttackInput(sessionId: state.sessionId)));
    }
    return super.close();
  }
}
