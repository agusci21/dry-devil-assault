import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/result/result.dart';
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
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

/// Drives the DoS wizard, the confirmation and the live execution console.
final class DosCubit extends Cubit<DosState> {
  DosCubit({
    required IDosService service,
    required DosTechniqueCatalog catalog,
    required ISystemInfoService systemInfo,
  }) : _service = service,
       _catalog = catalog,
       _systemInfo = systemInfo,
       super(const DosState.initial());

  /// Keeps the console bounded on the 512 MB target.
  static const int maxLogLines = 2000;

  final IDosService _service;
  final DosTechniqueCatalog _catalog;
  final ISystemInfoService _systemInfo;

  StreamSubscription<DosSessionEvent>? _eventSubscription;
  Timer? _elapsedTimer;
  DateTime? _startedAt;
  bool _initialized = false;

  /// Locally detected IPv4 used as the default target, if any.
  String? _localIp;

  /// Whether the operator edited the target by hand for this technique.
  bool _targetTouched = false;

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
        unawaited(_refreshLocalTarget());
      case CheckDosCapabilitiesFailed(:final error):
        emit(state.copyWith(phase: DosPhase.failed, error: error));
    }
  }

  void selectFamily(DosFamily family) {
    if (state.phase == DosPhase.running) return;
    // Families without a backend stay visible but cannot enter the wizard.
    if (!_catalog.supportsFamily(family)) return;
    _targetTouched = false;
    emit(
      state.copyWith(
        family: family,
        technique: null,
        target: '',
        params: const {},
        phase: DosPhase.selectingTechnique,
        error: null,
      ),
    );
  }

  void selectTechnique(DosTechniqueSpec technique) {
    if (state.phase == DosPhase.running) return;
    final spec = _catalog.byId(technique.id) ?? technique;
    if (!_catalog.supportsFamily(spec.family)) return;
    _targetTouched = false;
    emit(
      state.copyWith(
        family: spec.family,
        technique: spec,
        target: _defaultTarget(spec),
        params: _initialParams(spec),
        phase: DosPhase.configuringTarget,
        error: null,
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
    _targetTouched = true;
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

  /// Starts the configured run after the explicit confirmation step.
  Future<void> start() async {
    if (isClosed || state.isStarting || state.phase != DosPhase.confirming) {
      return;
    }
    if (state.technique == null) return;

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
    _targetTouched = false;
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
    final result = await _service.history(limit: 20);
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        emit(state.copyWith(history: value));
      case Failure():
        // History is optional: an unreadable history shows as empty and never
        // blocks the wizard.
        emit(state.copyWith(history: const []));
    }
  }

  /// Loads the history without blocking the wizard if the backend fails.
  Future<void> _loadHistoryQuietly() async {
    try {
      await loadHistory();
    } on Object {
      // History is optional; a failure must not block the wizard.
    }
  }

  /// Detects the local IPv4 and uses it as the default target.
  ///
  /// Best effort: a failed read or an unusable address keeps the current
  /// fallback and never breaks the wizard.
  Future<void> _refreshLocalTarget() async {
    if (isClosed) return;
    final output = await _systemInfo.getSystemInfo(const GetSystemInfoInput());
    if (isClosed) return;
    final info = switch (output) {
      GetSystemInfoSuccess(:final info) => info,
      GetSystemInfoFailed() => null,
    };
    if (info == null) return;
    final ip = _pickLocalIp(info.ipAddresses);
    if (ip == null) return;
    _localIp = ip;
    if (_targetTouched) return;
    final phase = state.phase;
    if (phase != DosPhase.configuringTarget &&
        phase != DosPhase.configuringParams &&
        phase != DosPhase.confirming) {
      return;
    }
    // Wireless techniques target a BSSID and local resource techniques
    // (DHCP starvation, MAC flood) run without an IP target.
    final technique = state.technique;
    if (technique == null ||
        !technique.requiresTarget ||
        technique.family == DosFamily.wireless) {
      return;
    }
    if (state.target == ip) return;
    emit(state.copyWith(target: ip));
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

  String _defaultTarget(DosTechniqueSpec spec) {
    if (!spec.requiresTarget) return '';
    final local = _localIp;
    return switch (spec.family) {
      DosFamily.transport ||
      DosFamily.application ||
      DosFamily.resource => local ?? '127.0.0.1',
      DosFamily.amplification => local ?? '192.168.1.1',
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
    if (spec.family == DosFamily.wireless) {
      final options = capabilities?.wirelessInterfaceOptions ?? const [];
      return options.isEmpty ? '' : options.first;
    }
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

/// Picks the first usable IPv4 address, preferring RFC 1918 private ranges.
///
/// Loopback, link-local, 0/8 and multicast/reserved (>= 224) are discarded.
/// Within the same preference the order reported by the system source wins.
String? _pickLocalIp(List<String> addresses) {
  String? best;
  var bestRank = 4;
  for (final address in addresses) {
    final octets = _parseIpv4(address);
    if (octets == null) continue;
    final rank = _ipRank(octets);
    if (rank == null) continue;
    if (rank >= bestRank) continue;
    best = '${octets[0]}.${octets[1]}.${octets[2]}.${octets[3]}';
    bestRank = rank;
    if (rank == 0) break;
  }
  return best;
}

List<int>? _parseIpv4(String text) {
  final parts = text.trim().split('.');
  if (parts.length != 4) return null;
  final octets = <int>[];
  for (final part in parts) {
    final value = int.tryParse(part);
    if (value == null || value < 0 || value > 255) return null;
    octets.add(value);
  }
  return octets;
}

/// `0` for 192.168/16, `1` for 10/8, `2` for 172.16/12, `3` for any other
/// unicast address and `null` when the address cannot be a local target.
///
/// The order keeps common home LANs ahead of Docker/libvirt bridges.
int? _ipRank(List<int> octets) {
  final first = octets[0];
  final second = octets[1];
  if (first == 0 || first == 127) return null;
  if (first == 169 && second == 254) return null;
  if (first >= 224) return null;
  if (first == 192 && second == 168) return 0;
  if (first == 10) return 1;
  if (first == 172 && second >= 16 && second <= 31) return 2;
  return 3;
}
