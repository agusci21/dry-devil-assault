// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/i_load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status_notifier.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/services/handshake/i_handshake_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/restore_interface/restore_interface_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/restore_interface/restore_interface_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/parser/i_handshake_parser.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_patch.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Wizard step shown by the remote Handshake screen.
enum HandshakeUiStep {
  environment,
  interface,
  target,
  options,
  confirm,
  running,
  summary,
}

/// Lifecycle of the remote capture.
enum HandshakeUiPhase { configuring, capturing, finishing, finished }

/// Mutable server-side state of the remote Handshake screen.
///
/// All work lives here instead of in a cubit so the screen can run inside the
/// headless control daemon, which is built without Flutter.
final class HandshakeUiState {
  HandshakeUiStep step = HandshakeUiStep.environment;
  HandshakeUiPhase phase = HandshakeUiPhase.configuring;
  bool initialized = false;

  bool environmentKnown = false;
  HandshakeToolInfo? toolInfo;
  bool isRoot = false;
  String? environmentError;

  List<WirelessInterface> interfaces = const [];
  bool interfacesLoading = false;
  String? interfacesError;

  HandshakeBackend? backend;
  WirelessInterfaceMode interfaceMode = WirelessInterfaceMode.unknown;

  HandshakeConfig config = const HandshakeConfig();
  List<WifiAccessPoint> accessPoints = const [];
  bool scanning = false;
  String? scanError;

  HandshakeOutcome outcome = HandshakeOutcome.none;
  HandshakeBand? effectiveBand;
  bool autoStopped = false;
  HandshakeStats stats = const HandshakeStats();
  final List<HandshakeEvent> events = [];
  final List<String> lines = [];

  /// Last injection phase mirrored from the session, if the backend exposes it.
  HandshakeInjectionStatus? injectionStatus;

  HandshakeConversion? conversion;
  String? conversionError;
  String? hashPath;
  String? capturePath;
  int? exitCode;
  DateTime? startedAt;
  DateTime? finishedAt;
  Duration? elapsed;

  bool historySaved = false;
  String? historyError;
  String? managementMessage;

  /// BSSIDs currently selected as capture targets.
  Set<String> get selectedBssids => {
    for (final target in config.targets) target.bssid,
  };

  /// Raw dump that still exists on disk, if any.
  String? get rawCapturePath {
    final result = conversion;
    if (result != null && result.hasHashes) return result.capturePath;
    return capturePath;
  }

  // Live handles. They are cleared as soon as their work ends so a state kept
  // alive by the remote UI service does not retain streams or timers.

  HandshakeScanSession? _scanSession;
  HandshakeSession? _session;
  StreamSubscription<String>? _scanStdoutSubscription;
  StreamSubscription<String>? _scanStderrSubscription;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  StreamSubscription<HandshakeConversion>? _liveHashSubscription;
  HandshakeInjectionStatusNotifier? _injectionListenable;
  void Function()? _injectionListener;
  HandshakeInjectionPhase? _lastInjectionPhase;
  String? _lastInjectionMessage;
  Timer? _apsPatchTimer;
  Timer? _elapsedTimer;
  Completer<void>? _captureOutputDone;
  bool _captureStdoutDone = false;
  bool _captureStderrDone = false;
  bool _captureStreamError = false;

  final Set<String> _seenAccessPoints = <String>{};
  final Set<String> _seenClients = <String>{};
  final Set<String> _targetHandshakes = <String>{};

  String _captureId = '';
  bool _scanStopped = false;
  String? _scanLastError;
  bool _starting = false;
  bool _captureActive = false;
  bool _cancelled = false;

  int _scanToken = 0;
  int _captureToken = 0;
}

/// Server-driven Handshake screen: wizard, live capture and summary.
///
/// It mirrors the state machine of `HandshakeCubit` without importing it, so
/// the control daemon can build the exact same tree.
final class HandshakeUiScreen implements IUiScreenDefinition {
  HandshakeUiScreen({
    required IHandshakeService service,
    required IHandshakeParser parser,
    required IHandshakeHistoryService history,
    this.networkActivity,
  }) : _service = service,
       _parser = parser,
       _history = history;

  static const int maxAccessPoints = 50;
  static const int maxLines = 2000;
  static const int maxEvents = 200;
  static const int maxDetailNetworks = 10;
  static const int maxSsidLength = 80;
  static const Duration elapsedTick = Duration(seconds: 1);
  static const Duration _apsPatchWindow = Duration(milliseconds: 250);
  static const Duration _streamCloseTimeout = Duration(seconds: 2);

  /// Bounded wait for the scan pipes to deliver their tail after exit.
  static const Duration _scanDrainTimeout = Duration(milliseconds: 300);

  final IHandshakeService _service;
  final IHandshakeParser _parser;
  final IHandshakeHistoryService _history;

  /// Actividad de red (última captura, crackeo y fallo por red).
  ///
  /// Queda reservada para la deuda **P22**: la UI local ya la consume vía
  /// `HandshakeCubit`, pero esta pantalla SDUI todavía no expone las fechas.
  /// Se inyecta aquí para que el mismo caso de uso esté disponible cuando la
  /// pantalla lo use, sin volver a tocar el composition root.
  final ILoadNetworkActivityUseCase? networkActivity;

  @override
  String get id => 'handshake';

  @override
  String get title => 'Handshake';

  @override
  Object createState() => HandshakeUiState();

  @override
  Future<void> initialize(Object rawState) async {
    if (rawState is! HandshakeUiState) return;
    final state = rawState;
    // Never re-run setup over a capture that is already in progress.
    if (state.initialized) return;
    state.initialized = true;
    await _loadEnvironment(state, advance: true);
  }

  @override
  bool isBusy(Object rawState) {
    if (rawState is! HandshakeUiState) return false;
    final state = rawState;
    return state.scanning ||
        state._starting ||
        state.phase == HandshakeUiPhase.capturing ||
        state.phase == HandshakeUiPhase.finishing;
  }

  @override
  UiScreen build(Object rawState) {
    final state = rawState as HandshakeUiState;
    final root = switch (state.phase) {
      HandshakeUiPhase.capturing ||
      HandshakeUiPhase.finishing => _runningRoot(state),
      HandshakeUiPhase.finished => _summaryRoot(state),
      HandshakeUiPhase.configuring => _wizardRoot(state),
    };
    return UiScreen(id: id, title: title, revision: 0, root: root);
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! HandshakeUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;
    switch (event.event) {
      case 'handshake.change':
        return _change(state, event);
      case 'handshake.interface':
        return _selectInterface(state, event);
      case 'handshake.backend':
        return _selectBackend(state, event);
      case 'handshake.ap':
        return _toggleAccessPoint(state, event);
      case 'handshake.scan':
        return _startScan(state, context);
      case 'handshake.scan.stop':
        return _stopScan(state);
      case 'handshake.clear':
        return _clearTargets(state);
      case 'handshake.next':
        return _next(state, context);
      case 'handshake.back':
        return _back(state);
      case 'handshake.env.retry':
        return _retryEnvironment(state);
      case 'handshake.interfaces.refresh':
        return _refreshInterfaces(state);
      case 'handshake.start':
        return _start(state, context);
      case 'handshake.stop':
        return _stop(state, context);
      case 'handshake.new':
        return _new(state);
      case 'handshake.edit':
        return _edit(state);
      case 'handshake.restore':
        return _restore(state);
      default:
        return _invalid(state);
    }
  }

  // ---------------------------------------------------------------------
  // Environment and interfaces
  // ---------------------------------------------------------------------

  Future<void> _loadEnvironment(
    HandshakeUiState state, {
    required bool advance,
  }) async {
    CheckHandshakeEnvironmentOutput environment;
    try {
      environment = await _service.checkEnvironment(
        const CheckHandshakeEnvironmentInput(),
      );
    } catch (error) {
      environment = CheckHandshakeEnvironmentFailed(UnexpectedError('$error'));
    }

    switch (environment) {
      case CheckHandshakeEnvironmentSuccess(:final toolInfo, :final isRoot):
        state
          ..environmentKnown = true
          ..toolInfo = toolInfo
          ..isRoot = isRoot
          ..backend = toolInfo.hasAny ? toolInfo.availableBackends.first : null
          ..environmentError = toolInfo.hasAny
              ? null
              : _message(const CouldNotExecute('no_capture_backend'));
      case CheckHandshakeEnvironmentFailed(:final error):
        state
          ..environmentKnown = true
          ..toolInfo = null
          ..backend = null
          ..environmentError = _message(error);
    }

    await _loadInterfaces(state);
    if (!advance) return;
    if (state.phase == HandshakeUiPhase.configuring &&
        state.step == HandshakeUiStep.environment) {
      state.step = HandshakeUiStep.interface;
    }
  }

  Future<void> _loadInterfaces(HandshakeUiState state) async {
    if (state.interfacesLoading) return;
    state
      ..interfacesLoading = true
      ..interfacesError = null;

    ListWirelessInterfacesOutput output;
    try {
      output = await _service.listInterfaces(
        const ListWirelessInterfacesInput(),
      );
    } catch (error) {
      output = ListWirelessInterfacesFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case ListWirelessInterfacesSuccess(:final interfaces):
        final selected = _pickInterface(interfaces, state.config.interfaceName);
        state
          ..interfaces = interfaces
          ..interfaceMode = selected?.mode ?? WirelessInterfaceMode.unknown
          ..interfacesLoading = false
          ..interfacesError = null
          ..config = state.config.copyWith(interfaceName: selected?.name);
      case ListWirelessInterfacesFailed(:final error):
        state
          ..interfacesLoading = false
          ..interfacesError = _message(error);
    }
  }

  WirelessInterface? _pickInterface(
    List<WirelessInterface> interfaces,
    String current,
  ) {
    if (interfaces.isEmpty) return null;
    for (final item in interfaces) {
      if (item.name == current) return item;
    }
    for (final item in interfaces) {
      if (item.monitorSupported) return item;
    }
    return interfaces.first;
  }

  Future<UiReduceResult> _retryEnvironment(HandshakeUiState state) async {
    if (state.phase != HandshakeUiPhase.configuring) {
      return UiReduceResult(state: state, screen: build(state));
    }
    await _loadEnvironment(state, advance: false);
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _refreshInterfaces(HandshakeUiState state) async {
    if (state.phase != HandshakeUiPhase.configuring || state.scanning) {
      return UiReduceResult(state: state, screen: build(state));
    }
    await _loadInterfaces(state);
    return UiReduceResult(state: state, screen: build(state));
  }

  // ---------------------------------------------------------------------
  // Wizard navigation and field changes
  // ---------------------------------------------------------------------

  UiReduceResult _change(HandshakeUiState state, UiEvent event) {
    final node = event.node;
    if (node == null) return _invalid(state);
    final value = event.value;

    switch (node) {
      case 'handshake.passive':
        if (value is! bool) return _invalid(state);
        state.config = state.config.copyWith(passive: value);
      case 'handshake.stopFirst':
        if (value is! bool) return _invalid(state);
        state.config = state.config.copyWith(
          stopAfterFirstHandshake: value && state.config.targets.isNotEmpty,
        );
      case 'handshake.duration':
        final minutes = _intValue(value);
        if (minutes == null) return _invalid(state);
        state.config = state.config.copyWith(
          durationMinutes: minutes < 0 ? 0 : (minutes > 120 ? 120 : minutes),
        );
      case 'handshake.band':
        final band = _byName(HandshakeBand.values, value);
        if (band == null) return _invalid(state);
        state.config = state.config.copyWith(band: band);
      default:
        return _invalid(state);
    }

    // The client already owns the field value while editing; no echo needed.
    return UiReduceResult(state: state);
  }

  UiReduceResult _selectInterface(HandshakeUiState state, UiEvent event) {
    if (state.phase != HandshakeUiPhase.configuring) return _invalid(state);
    final value = event.value;
    if (value is! String || value.isEmpty) return _invalid(state);
    if (!state.interfaces.any((item) => item.name == value)) {
      return _invalid(state);
    }
    if (value == state.config.interfaceName) {
      return UiReduceResult(state: state, screen: build(state));
    }
    _cancelScan(state);
    state
      ..accessPoints = const []
      ..scanError = null
      ..managementMessage = null
      ..config = state.config.copyWith(
        interfaceName: value,
        targets: const [],
        stopAfterFirstHandshake: false,
      );
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _selectBackend(HandshakeUiState state, UiEvent event) {
    if (state.phase != HandshakeUiPhase.configuring) return _invalid(state);
    final value = event.value;
    if (value is! String) return _invalid(state);
    final info = state.toolInfo;
    if (info == null) return _invalid(state);
    HandshakeBackend? backend;
    for (final candidate in info.availableBackends) {
      if (candidate.name == value) {
        backend = candidate;
        break;
      }
    }
    if (backend == null || !info.availableBackends.contains(backend)) {
      return _invalid(state);
    }
    if (state.backend == backend) {
      return UiReduceResult(state: state, screen: build(state));
    }
    _cancelScan(state);
    state
      ..backend = backend
      ..accessPoints = const []
      ..scanError = null
      ..managementMessage = null
      ..config = state.config.copyWith(
        targets: const [],
        stopAfterFirstHandshake: false,
      );
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _toggleAccessPoint(HandshakeUiState state, UiEvent event) {
    if (state.phase != HandshakeUiPhase.configuring) return _invalid(state);
    final value = event.value;
    if (value is! String || value.isEmpty) return _invalid(state);
    WifiAccessPoint? accessPoint;
    for (final item in state.accessPoints) {
      if (item.bssid == value) {
        accessPoint = item;
        break;
      }
    }
    if (accessPoint == null) return _invalid(state);

    final targets = [...state.config.targets];
    final wasEmpty = targets.isEmpty;
    final index = targets.indexWhere((item) => item.bssid == value);
    if (index >= 0) {
      targets.removeAt(index);
    } else {
      targets.add(accessPoint);
    }
    state.config = state.config.copyWith(
      targets: targets,
      // Elegir la primera red activa el auto-stop; al agregar más redes se
      // respeta la elección del operador (ver el cubit).
      stopAfterFirstHandshake: targets.isEmpty
          ? false
          : (wasEmpty ? true : state.config.stopAfterFirstHandshake),
    );
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _clearTargets(HandshakeUiState state) {
    if (state.phase != HandshakeUiPhase.configuring) return _invalid(state);
    state.config = state.config.copyWith(
      targets: const [],
      stopAfterFirstHandshake: false,
    );
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _next(
    HandshakeUiState state,
    UiScreenContext context,
  ) async {
    if (state.phase != HandshakeUiPhase.configuring) return _invalid(state);
    switch (state.step) {
      case HandshakeUiStep.environment:
        state.step = HandshakeUiStep.interface;
        return UiReduceResult(state: state, screen: build(state));
      case HandshakeUiStep.interface:
        if (state.backend == null || !state.config.hasInterface) {
          return UiReduceResult(state: state, screen: build(state));
        }
        state.step = HandshakeUiStep.target;
        if (state.accessPoints.isEmpty) {
          return _startScan(state, context);
        }
        return UiReduceResult(state: state, screen: build(state));
      case HandshakeUiStep.target:
        if (state.backend == null || !state.config.hasInterface) {
          return UiReduceResult(state: state, screen: build(state));
        }
        _cancelScan(state);
        state.step = HandshakeUiStep.options;
        return UiReduceResult(state: state, screen: build(state));
      case HandshakeUiStep.options:
        state.step = HandshakeUiStep.confirm;
        return UiReduceResult(state: state, screen: build(state));
      case HandshakeUiStep.confirm:
      case HandshakeUiStep.running:
      case HandshakeUiStep.summary:
        return UiReduceResult(state: state, screen: build(state));
    }
  }

  UiReduceResult _back(HandshakeUiState state) {
    if (state.phase != HandshakeUiPhase.configuring) return _invalid(state);
    switch (state.step) {
      case HandshakeUiStep.target:
        _cancelScan(state);
        state.step = HandshakeUiStep.interface;
      case HandshakeUiStep.options:
        state.step = HandshakeUiStep.target;
      case HandshakeUiStep.confirm:
        state.step = HandshakeUiStep.options;
      case HandshakeUiStep.environment:
      case HandshakeUiStep.interface:
      case HandshakeUiStep.running:
      case HandshakeUiStep.summary:
        break;
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  // ---------------------------------------------------------------------
  // Discovery
  // ---------------------------------------------------------------------

  Future<UiReduceResult> _startScan(
    HandshakeUiState state,
    UiScreenContext context,
  ) async {
    final backend = state.backend;
    if (state.scanning ||
        state.phase != HandshakeUiPhase.configuring ||
        !state.config.hasInterface ||
        backend == null) {
      return UiReduceResult(state: state, screen: build(state));
    }

    final token = ++state._scanToken;
    state
      .._scanStopped = false
      .._scanLastError = null
      ..scanning = true
      ..accessPoints = const []
      ..scanError = null
      ..managementMessage = null;
    _cancelScanSubscriptions(state);

    ScanAccessPointsOutput output;
    try {
      output = await _service.scanAccessPoints(
        ScanAccessPointsInput(
          backend: backend,
          interfaceName: state.config.interfaceName,
        ),
      );
    } catch (error) {
      output = ScanAccessPointsFailed(UnexpectedError('$error'));
    }

    if (token != state._scanToken || !state.scanning) {
      if (output case ScanAccessPointsSuccess(:final session)) {
        session.stop();
      }
      return UiReduceResult(state: state, screen: build(state));
    }

    switch (output) {
      case ScanAccessPointsSuccess(:final session):
        if (state._scanStopped) session.stop();
        final seeded = session.accessPoints.length > maxAccessPoints
            ? session.accessPoints.sublist(0, maxAccessPoints)
            : session.accessPoints;
        state
          ..interfaceMode = session.mode
          ..accessPoints = seeded
          .._scanSession = session;
        final stdoutDone = Completer<void>();
        final stdoutSub = session.stdoutLines.listen(
          (line) => _onScanLine(state, context, token, line),
          onError: (Object _) {},
          onDone: stdoutDone.complete,
        );
        state._scanStdoutSubscription = stdoutSub;
        final stderrDone = Completer<void>();
        final stderrSub = session.stderrLines.listen(
          (line) => _onScanStderr(state, token, line),
          onError: (Object _) {},
          onDone: stderrDone.complete,
        );
        state._scanStderrSubscription = stderrSub;
        // La sesión de descubrimiento termina por exitCode o stop; la ventana
        // la aplica el repositorio. The process exit code is the single source
        // of truth for the end of the scan.
        unawaited(() async {
          int exitCode;
          try {
            exitCode = await session.exitCode;
          } on Object {
            exitCode = -1;
          }
          // hcxdumptool can exit before the last stderr line is delivered.
          // Drain this session's pipes (bounded) so `_scanLastError` reaches
          // `_finishScan` and the operator sees the real cause.
          await _drainScanOutput(stdoutDone, stderrDone);
          _finishScan(state, context, token, session, exitCode);
        }());
      case ScanAccessPointsFailed(:final error):
        state
          ..scanning = false
          ..scanError = _message(error);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _stopScan(HandshakeUiState state) {
    if (!state.scanning) {
      return UiReduceResult(state: state, screen: build(state));
    }
    state._scanStopped = true;
    state._scanSession?.stop();
    return UiReduceResult(state: state, screen: build(state));
  }

  void _onScanLine(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    String line,
  ) {
    if (token != state._scanToken || !state.scanning) return;
    final backend = state.backend;
    if (backend == null) return;
    final accessPoint = backend == HandshakeBackend.airmon
        ? _parser.parseNmcliScanLine(line)
        : _parser.parseScanLine(
            line,
            state.toolInfo?.hcx?.version ?? backend.hcxVersion!,
          );
    if (accessPoint == null) return;

    final byBssid = <String, WifiAccessPoint>{
      for (final item in state.accessPoints) item.bssid: item,
    };
    final existing = byBssid[accessPoint.bssid];
    if (existing != null &&
        existing.signalDbm >= accessPoint.signalDbm &&
        existing.ssid.isNotEmpty) {
      return;
    }
    byBssid[accessPoint.bssid] = accessPoint;
    final list = byBssid.values.toList()
      ..sort((a, b) => b.signalDbm.compareTo(a.signalDbm));
    if (list.length > maxAccessPoints) {
      list.removeRange(maxAccessPoints, list.length);
    }
    state.accessPoints = list;
    _scheduleAccessPointsPatch(state, context, token);
  }

  /// Coalesces bursts of discovered networks into one list patch.
  void _scheduleAccessPointsPatch(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
  ) {
    state._apsPatchTimer ??= Timer(_apsPatchWindow, () {
      state._apsPatchTimer = null;
      if (token != state._scanToken || !state.scanning) return;
      context.emitPatches([
        UiSetPatch(
          id: 'handshake.aps',
          path: 'items',
          value: _accessPointItems(state),
        ),
      ]);
    });
  }

  void _onScanStderr(HandshakeUiState state, int token, String line) {
    if (token != state._scanToken || !state.scanning) return;
    final event = _parser.parseStderrLine(line, DateTime.now());
    if (event == null) return;
    state._scanLastError = event.text;
  }

  void _finishScan(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    HandshakeScanSession session,
    int exitCode,
  ) {
    if (token != state._scanToken || !state.scanning) return;
    if (!identical(state._scanSession, session)) return;

    state._apsPatchTimer?.cancel();
    state._apsPatchTimer = null;
    state._scanSession = null;
    _cancelScanSubscriptions(state);
    session.stop();

    String? error;
    if (!state._scanStopped && state.accessPoints.isEmpty) {
      error =
          state._scanLastError ??
          (exitCode == 0
              ? 'No se detectaron redes. Prueba otra banda o un adaptador '
                    'con monitor mode.'
              : 'El escaneo terminó con código $exitCode.');
    } else if (!state._scanStopped && state._scanLastError != null) {
      error = state._scanLastError;
    }
    state
      ..scanning = false
      ..scanError = error;
    context.emitScreen(build(state));
  }

  /// Fully abandons a running discovery and invalidates its callbacks.
  void _cancelScan(HandshakeUiState state) {
    state._scanToken++;
    state._scanStopped = true;
    state._apsPatchTimer?.cancel();
    state._apsPatchTimer = null;
    state._scanSession?.stop();
    state._scanSession = null;
    _cancelScanSubscriptions(state);
    state.scanning = false;
  }

  void _cancelScanSubscriptions(HandshakeUiState state) {
    unawaited(state._scanStdoutSubscription?.cancel());
    unawaited(state._scanStderrSubscription?.cancel());
    state._scanStdoutSubscription = null;
    state._scanStderrSubscription = null;
  }

  /// Waits briefly for the scan pipes to close after the process exited.
  ///
  /// Presentation-only draining: it lets the last stderr line reach
  /// `_scanLastError` before `_finishScan` closes the state. The completion
  /// futures resolve as soon as each pipe closes; the timeout is only the
  /// safety net for a pipe that never closes.
  Future<void> _drainScanOutput(
    Completer<void> stdoutDone,
    Completer<void> stderrDone,
  ) async {
    try {
      await Future.wait([
        stdoutDone.future,
        stderrDone.future,
      ]).timeout(_scanDrainTimeout);
    } on Object {
      // The pipe may stay open; the scan still has to finish.
    }
  }

  // ---------------------------------------------------------------------
  // Capture
  // ---------------------------------------------------------------------

  Future<UiReduceResult> _start(
    HandshakeUiState state,
    UiScreenContext context,
  ) async {
    final backend = state.backend;
    if (state.phase != HandshakeUiPhase.configuring ||
        state.step != HandshakeUiStep.confirm ||
        state.scanning ||
        state._starting ||
        backend == null ||
        !state.config.hasInterface) {
      return UiReduceResult(state: state, screen: build(state));
    }

    state
      .._starting = true
      .._cancelled = false
      ..autoStopped = false
      ..outcome = HandshakeOutcome.none
      ..stats = const HandshakeStats()
      ..conversion = null
      ..conversionError = null
      ..hashPath = null
      ..capturePath = null
      ..exitCode = null
      ..startedAt = null
      ..finishedAt = null
      ..elapsed = Duration.zero
      ..historySaved = false
      ..historyError = null
      ..managementMessage = null;
    state.events.clear();
    state.lines.clear();
    state._seenAccessPoints.clear();
    state._seenClients.clear();

    final captureId = DateTime.now().microsecondsSinceEpoch.toString();
    state._captureId = captureId;
    final config = state.config;
    final token = ++state._captureToken;

    StartHandshakeCaptureOutput output;
    try {
      output = await _service.startCapture(
        StartHandshakeCaptureInput(
          backend: backend,
          config: config,
          captureId: captureId,
        ),
      );
    } catch (error) {
      output = StartHandshakeCaptureFailed(UnexpectedError('$error'));
    } finally {
      state._starting = false;
    }

    if (token != state._captureToken ||
        state.phase != HandshakeUiPhase.configuring) {
      if (output case StartHandshakeCaptureSuccess(:final session)) {
        state.effectiveBand = session.effectiveBand;
        session.stop();
      }
      return UiReduceResult(state: state, screen: build(state));
    }

    switch (output) {
      case StartHandshakeCaptureSuccess(:final session):
        final now = DateTime.now();
        state
          .._session = session
          .._captureActive = true
          ..effectiveBand = session.effectiveBand
          ..phase = HandshakeUiPhase.capturing
          ..step = HandshakeUiStep.running
          ..startedAt = now
          ..finishedAt = null
          ..elapsed = Duration.zero
          ..hashPath = session.hashPath
          ..capturePath = session.pcapngPath
          ..interfaceMode = WirelessInterfaceMode.monitor;
        _attachInjectionStatus(state, context, token, session);
        state._targetHandshakes.clear();
        state._captureOutputDone = Completer<void>();
        state._captureStdoutDone = false;
        state._captureStderrDone = false;
        state._captureStreamError = false;
        state._stdoutSubscription = session.stdoutLines.listen(
          (line) => _onCaptureLine(state, context, token, line),
          onError: (Object _) {
            if (token == state._captureToken) {
              state._captureStreamError = true;
            }
          },
          onDone: () => _markCaptureOutputDone(state, token, stdout: true),
        );
        state._stderrSubscription = session.stderrLines.listen(
          (line) => _onCaptureStderr(state, context, token, line),
          onError: (Object _) {
            if (token == state._captureToken) {
              state._captureStreamError = true;
            }
          },
          onDone: () => _markCaptureOutputDone(state, token, stdout: false),
        );
        final liveHashes = session.liveHashes;
        if (liveHashes != null) {
          state._liveHashSubscription = liveHashes.listen(
            (conversion) => _onLiveHashes(state, context, token, conversion),
          );
        }
        _startElapsedTimer(state, context, token);
        unawaited(_awaitCaptureExit(state, context, token, session));
        return UiReduceResult(state: state, screen: build(state));

      case StartHandshakeCaptureFailed(:final error):
        final now = DateTime.now();
        state
          ..phase = HandshakeUiPhase.finished
          ..step = HandshakeUiStep.summary
          ..outcome = HandshakeOutcome.failed
          ..finishedAt = now
          ..elapsed = Duration.zero
          ..conversionError = _message(error);
        _appendConsoleLine(state, error.message, now);
        return UiReduceResult(state: state, screen: build(state));
    }
  }

  Future<void> _awaitCaptureExit(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    HandshakeSession session,
  ) async {
    try {
      final exitCode = await session.exitCode;
      final outputDone = state._captureOutputDone;
      if (outputDone != null && !outputDone.isCompleted) {
        await outputDone.future.timeout(_streamCloseTimeout, onTimeout: () {});
      }
      await _onCaptureExit(
        state,
        context,
        token,
        state._captureStreamError ? -1 : exitCode,
      );
    } on Object {
      await _onCaptureExit(state, context, token, -1);
    }
  }

  void _markCaptureOutputDone(
    HandshakeUiState state,
    int token, {
    required bool stdout,
  }) {
    if (token != state._captureToken) return;
    if (stdout) {
      state._captureStdoutDone = true;
    } else {
      state._captureStderrDone = true;
    }
    final completer = state._captureOutputDone;
    if (completer == null ||
        completer.isCompleted ||
        !state._captureStdoutDone ||
        !state._captureStderrDone) {
      return;
    }
    completer.complete();
  }

  void _onCaptureLine(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    String line,
  ) {
    if (!_captureCallbackAllowed(state, token)) return;
    final backend = state.backend;
    if (backend == null) return;
    final version = backend == HandshakeBackend.airmon
        ? null
        : (state.toolInfo?.hcx?.version ?? backend.hcxVersion);
    final now = DateTime.now();
    final event = version == null
        ? _parser.parseAirmonCaptureLine(line, now)
        : _parser.parseCaptureLine(line, version, now);
    if (event == null) return;
    _addEvent(state, context, token, event);
  }

  void _onCaptureStderr(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    String line,
  ) {
    if (!_captureCallbackAllowed(state, token)) return;
    final event = _parser.parseStderrLine(line, DateTime.now());
    if (event == null) return;
    _addEvent(state, context, token, event);
  }

  bool _captureCallbackAllowed(HandshakeUiState state, int token) {
    return token == state._captureToken &&
        state._captureActive &&
        state.phase == HandshakeUiPhase.capturing;
  }

  void _addEvent(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    HandshakeEvent event,
  ) {
    if (!_captureCallbackAllowed(state, token)) return;
    final newAccessPoint =
        event.bssid != null && !state._seenAccessPoints.contains(event.bssid);
    final newClient =
        event.client != null && !state._seenClients.contains(event.client);
    final isInventory =
        event.kind == HandshakeEventKind.accessPoint ||
        event.kind == HandshakeEventKind.client;
    if (isInventory && !newAccessPoint && !newClient) return;
    if (event.bssid != null) state._seenAccessPoints.add(event.bssid!);
    if (event.client != null) state._seenClients.add(event.client!);

    state.events.add(event);
    if (state.events.length > maxEvents) {
      state.events.removeRange(0, state.events.length - maxEvents);
    }
    state.stats = state.stats.add(
      event,
      newAccessPoint: newAccessPoint,
      newClient: newClient,
    );
    final line = '${_shortTime(event.timestamp)} ${event.text}';
    _appendConsoleLine(state, event.text, event.timestamp);
    context.emitPatches([
      UiAppendPatch(id: 'handshake.console', value: [line], max: maxLines),
      UiSetPatch(
        id: 'handshake.stats',
        path: 'value',
        value: _statsText(state.stats),
      ),
    ]);

    final usable =
        event.kind == HandshakeEventKind.complete ||
        event.kind == HandshakeEventKind.pmkid;
    if (usable) {
      _registerTargetHandshake(state, event.bssid);
      _maybeAutoStop(state, context);
    }
  }

  /// Mirrors the injection phase into the remote screen.
  ///
  /// The notifier is owned by the repository: this screen only adds and removes
  /// its own listener and never disposes it.
  void _attachInjectionStatus(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    HandshakeSession session,
  ) {
    _detachInjectionStatus(state);
    final listenable = session.injectionStatus;
    if (listenable == null) return;

    void onChange() {
      if (token != state._captureToken || !state._captureActive) return;
      final status = listenable.value;
      if (status.phase == state._lastInjectionPhase &&
          status.message == state._lastInjectionMessage) {
        return;
      }
      state
        .._lastInjectionPhase = status.phase
        .._lastInjectionMessage = status.message
        ..injectionStatus = status;
      if (status.isWarning) {
        _addEvent(
          state,
          context,
          token,
          HandshakeEvent(
            text: status.message,
            kind: status.phase == HandshakeInjectionPhase.unavailable
                ? HandshakeEventKind.error
                : HandshakeEventKind.warning,
            timestamp: DateTime.now(),
          ),
        );
      }
      context.emitScreen(build(state));
    }

    state
      .._injectionListenable = listenable
      .._injectionListener = onChange;
    listenable.addListener(onChange);
    onChange();
  }

  void _detachInjectionStatus(HandshakeUiState state) {
    final listenable = state._injectionListenable;
    final listener = state._injectionListener;
    if (listenable != null && listener != null) {
      listenable.removeListener(listener);
    }
    state
      .._injectionListenable = null
      .._injectionListener = null
      .._lastInjectionPhase = null
      .._lastInjectionMessage = null
      ..injectionStatus = null;
  }

  void _onLiveHashes(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    HandshakeConversion conversion,
  ) {
    if (token != state._captureToken ||
        !state._captureActive ||
        !conversion.hasHashes) {
      return;
    }
    final bssid = conversion.networks.isEmpty
        ? null
        : conversion.networks.first.bssid;
    if (conversion.eapolCount > state.stats.eapol) {
      _addEvent(
        state,
        context,
        token,
        HandshakeEvent(
          text: 'Handshake EAPOL detectado en vivo (${conversion.eapolCount})',
          kind: HandshakeEventKind.complete,
          timestamp: DateTime.now(),
          bssid: bssid,
        ),
      );
    }
    if (conversion.pmkidCount > state.stats.pmkid) {
      _addEvent(
        state,
        context,
        token,
        HandshakeEvent(
          text: 'PMKID detectado en vivo (${conversion.pmkidCount})',
          kind: HandshakeEventKind.pmkid,
          timestamp: DateTime.now(),
          bssid: bssid,
        ),
      );
    }
    for (final network in conversion.networks) {
      _registerTargetHandshake(state, network.bssid);
    }
    _maybeAutoStop(state, context);
    state.stats = state.stats.copyWith(
      eapol: conversion.eapolCount,
      pmkid: conversion.pmkidCount,
    );
    context.emitPatches([
      UiSetPatch(
        id: 'handshake.stats',
        path: 'value',
        value: _statsText(state.stats),
      ),
    ]);
  }

  void _registerTargetHandshake(HandshakeUiState state, String? bssid) {
    if (bssid == null || state.config.targets.isEmpty) return;
    final normalized = _parser.normalizeBssid(bssid);
    final isSelected = state.config.targets.any(
      (target) => _parser.normalizeBssid(target.bssid) == normalized,
    );
    if (isSelected) state._targetHandshakes.add(normalized);
  }

  bool _allTargetsCaptured(HandshakeUiState state) {
    final targets = state.config.targets;
    if (targets.isEmpty) return false;
    return targets.every(
      (target) => state._targetHandshakes.contains(
        _parser.normalizeBssid(target.bssid),
      ),
    );
  }

  void _maybeAutoStop(HandshakeUiState state, UiScreenContext context) {
    if (state.autoStopped ||
        state.phase != HandshakeUiPhase.capturing ||
        !state.config.stopAfterFirstHandshake ||
        state.config.targets.isEmpty ||
        !_allTargetsCaptured(state)) {
      return;
    }
    state.autoStopped = true;
    _stopCapture(state, cancelled: false);
    context.emitScreen(build(state));
  }

  void _appendConsoleLine(
    HandshakeUiState state,
    String text,
    DateTime timestamp,
  ) {
    state.lines.add('${_shortTime(timestamp)} $text');
    if (state.lines.length > maxLines) {
      state.lines.removeRange(0, state.lines.length - maxLines);
    }
  }

  void _startElapsedTimer(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
  ) {
    state._elapsedTimer?.cancel();
    state._elapsedTimer = Timer.periodic(elapsedTick, (_) {
      if (token != state._captureToken ||
          state.phase != HandshakeUiPhase.capturing) {
        return;
      }
      final elapsed = _elapsedUntil(state, DateTime.now()) ?? Duration.zero;
      state.elapsed = elapsed;
      context.emitPatches([
        UiSetPatch(
          id: 'handshake.elapsed',
          path: 'value',
          value: _formatDuration(elapsed),
        ),
      ]);
      final limit = state.config.durationMinutes;
      if (limit > 0 && elapsed.inSeconds >= limit * 60) {
        _stopCapture(state, cancelled: true);
        context.emitScreen(build(state));
      }
    });
  }

  UiReduceResult _stop(HandshakeUiState state, UiScreenContext context) {
    if (state.phase != HandshakeUiPhase.capturing) {
      return UiReduceResult(state: state, screen: build(state));
    }
    _stopCapture(state, cancelled: true);
    context.emitPatches([
      const UiSetPatch(
        id: 'handshake.phase',
        path: 'value',
        value: 'Finalizando',
      ),
    ]);
    return UiReduceResult(state: state, screen: build(state));
  }

  void _stopCapture(HandshakeUiState state, {required bool cancelled}) {
    if (state.phase != HandshakeUiPhase.capturing) return;
    if (cancelled) state._cancelled = true;
    state._elapsedTimer?.cancel();
    state._elapsedTimer = null;
    state.elapsed = _elapsedUntil(state, DateTime.now()) ?? state.elapsed;
    state.phase = HandshakeUiPhase.finishing;
    _detachInjectionStatus(state);
    state._session?.stop();
  }

  Future<void> _onCaptureExit(
    HandshakeUiState state,
    UiScreenContext context,
    int token,
    int exitCode,
  ) async {
    if (token != state._captureToken || !state._captureActive) return;
    state._captureActive = false;
    state._elapsedTimer?.cancel();
    state._elapsedTimer = null;
    _cancelCaptureSubscriptions(state);
    state._captureOutputDone = null;

    final session = state._session;
    if (session == null) return;
    state._session = null;
    if (state.backend == HandshakeBackend.airmon) {
      // airodump-ng may exit on its own; stop the optional companion.
      session.stop();
    }

    final finishedAt = DateTime.now();
    final elapsed = _elapsedUntil(state, finishedAt) ?? Duration.zero;
    if (!state.autoStopped &&
        state.config.stopAfterFirstHandshake &&
        state.config.targets.length == 1 &&
        !state._cancelled &&
        exitCode == 0) {
      state.autoStopped = true;
      state._targetHandshakes.add(
        _parser.normalizeBssid(state.config.targets.first.bssid),
      );
    }
    var outcome = state._cancelled
        ? HandshakeOutcome.cancelled
        : state.autoStopped
        ? HandshakeOutcome.completed
        : exitCode == 0
        ? HandshakeOutcome.completed
        : HandshakeOutcome.failed;

    state
      ..phase = HandshakeUiPhase.finishing
      ..outcome = outcome
      ..exitCode = exitCode
      ..finishedAt = finishedAt
      ..elapsed = elapsed;
    context.emitScreen(build(state));

    final targets = state.config.targets;
    final singleTarget = targets.length == 1 ? targets.first : null;

    HandshakeConversion? conversion;
    String? conversionError;
    try {
      final output = await _service.finishCapture(
        FinishHandshakeCaptureInput(
          backend: state.backend!,
          interfaceName: state.config.interfaceName,
          pcapngPath: session.pcapngPath,
          hashPath: session.hashPath,
          monitorInterface: session.monitorInterface,
          targetBssid: singleTarget?.bssid,
          canConvert: state.toolInfo?.convertToolVersion != null,
          keepRawCapture:
              state._cancelled || outcome == HandshakeOutcome.failed,
        ),
      );
      switch (output) {
        case FinishHandshakeCaptureSuccess(conversion: final result):
          conversion = result;
        case FinishHandshakeCaptureFailed(:final error):
          conversionError = _message(error);
          if (outcome == HandshakeOutcome.completed) {
            outcome = HandshakeOutcome.failed;
          }
      }
    } catch (error) {
      conversionError = UnexpectedError('$error').message;
      if (outcome == HandshakeOutcome.completed) {
        outcome = HandshakeOutcome.failed;
      }
    }
    if (token != state._captureToken) return;

    state
      ..conversion = conversion
      ..conversionError = conversionError
      ..outcome = outcome;

    final record = HandshakeRecord(
      id: state._captureId,
      interfaceName: state.config.interfaceName,
      outcome: outcome,
      passive: state.config.passive,
      startedAt: state.startedAt ?? finishedAt,
      finishedAt: finishedAt,
      duration: elapsed,
      targetBssid: singleTarget?.bssid,
      targetSsid: _targetLabel(targets),
      channel: singleTarget?.channel,
      exitCode: exitCode,
      hashPath: conversion != null && conversion.hasHashes
          ? session.hashPath
          : null,
      capturePath:
          conversion?.capturePath ??
          (outcome == HandshakeOutcome.cancelled ||
                  outcome == HandshakeOutcome.failed ||
                  conversion == null ||
                  !conversion.hasHashes
              ? session.pcapngPath
              : null),
      hashCount: conversion?.hashCount ?? 0,
      eapolCount: conversion?.eapolCount ?? 0,
      pmkidCount: conversion?.pmkidCount ?? 0,
      accessPointCount: state.stats.accessPoints,
      clientCount: state.stats.clients,
      networks: conversion?.networks ?? const [],
      error: conversionError,
    );

    SaveHandshakeCaptureOutput saved;
    try {
      saved = await _history.save(SaveHandshakeCaptureInput(record));
    } catch (error) {
      saved = SaveHandshakeCaptureFailed(UnexpectedError('$error'));
    }
    if (token != state._captureToken) return;
    state
      ..historySaved = saved is SaveHandshakeCaptureSuccess
      ..historyError = saved is SaveHandshakeCaptureFailed
          ? _message(saved.error)
          : null;

    // Always try to hand the adapter back, even when conversion failed.
    try {
      final restore = await _service.restoreManagedInterface(
        RestoreManagedInterfaceInput(state.config.interfaceName),
      );
      switch (restore) {
        case RestoreManagedInterfaceSuccess(:final result):
          state
            ..managementMessage = result.wasMonitor
                ? 'Adaptador restaurado a modo gestionado.'
                : 'El adaptador ya estaba en modo gestionado.'
            ..interfaceMode = WirelessInterfaceMode.managed;
        case RestoreManagedInterfaceFailed(:final error):
          state.managementMessage = _message(error);
      }
    } catch (error) {
      state.managementMessage = UnexpectedError('$error').message;
    }
    if (token != state._captureToken) return;

    state
      ..phase = HandshakeUiPhase.finished
      ..step = HandshakeUiStep.summary;
    context.emitScreen(build(state));
  }

  void _cancelCaptureSubscriptions(HandshakeUiState state) {
    unawaited(state._stdoutSubscription?.cancel());
    unawaited(state._stderrSubscription?.cancel());
    unawaited(state._liveHashSubscription?.cancel());
    state._stdoutSubscription = null;
    state._stderrSubscription = null;
    state._liveHashSubscription = null;
    _detachInjectionStatus(state);
  }

  // ---------------------------------------------------------------------
  // Reset and interface restoration
  // ---------------------------------------------------------------------

  UiReduceResult _new(HandshakeUiState state) {
    _stopEverything(state);
    state
      ..phase = HandshakeUiPhase.configuring
      ..step = HandshakeUiStep.interface
      ..accessPoints = const []
      ..scanError = null
      ..config = state.config.copyWith(
        targets: const [],
        stopAfterFirstHandshake: false,
      );
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _edit(HandshakeUiState state) {
    _stopEverything(state);
    state
      ..phase = HandshakeUiPhase.configuring
      ..step = HandshakeUiStep.confirm;
    return UiReduceResult(state: state, screen: build(state));
  }

  void _stopEverything(HandshakeUiState state) {
    state._captureToken++;
    _cancelScan(state);
    state._session?.stop();
    state._session = null;
    state._captureActive = false;
    state._starting = false;
    state._elapsedTimer?.cancel();
    state._elapsedTimer = null;
    state._captureOutputDone = null;
    _cancelCaptureSubscriptions(state);

    state
      .._cancelled = false
      ..autoStopped = false
      ..outcome = HandshakeOutcome.none
      ..effectiveBand = null
      ..stats = const HandshakeStats()
      ..conversion = null
      ..conversionError = null
      ..hashPath = null
      ..capturePath = null
      ..exitCode = null
      ..startedAt = null
      ..finishedAt = null
      ..elapsed = null
      ..historySaved = false
      ..historyError = null
      ..managementMessage = null;
    state.events.clear();
    state.lines.clear();
    state._seenAccessPoints.clear();
    state._seenClients.clear();
  }

  Future<UiReduceResult> _restore(HandshakeUiState state) async {
    if (!state.config.hasInterface ||
        state.phase == HandshakeUiPhase.capturing ||
        state.phase == HandshakeUiPhase.finishing ||
        state.scanning) {
      return UiReduceResult(state: state, screen: build(state));
    }
    state.managementMessage = null;
    try {
      final output = await _service.restoreManagedInterface(
        RestoreManagedInterfaceInput(state.config.interfaceName),
      );
      switch (output) {
        case RestoreManagedInterfaceSuccess(:final result):
          state
            ..managementMessage = result.wasMonitor
                ? 'Adaptador restaurado a modo gestionado.'
                : 'El adaptador ya estaba en modo gestionado.'
            ..interfaceMode = WirelessInterfaceMode.managed;
        case RestoreManagedInterfaceFailed(:final error):
          state.managementMessage = _message(error);
      }
    } catch (error) {
      state.managementMessage = UnexpectedError('$error').message;
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  // ---------------------------------------------------------------------
  // Screen tree
  // ---------------------------------------------------------------------

  UiNode _wizardRoot(HandshakeUiState state) {
    final body = switch (state.step) {
      HandshakeUiStep.environment ||
      HandshakeUiStep.interface => _interfaceBody(state),
      HandshakeUiStep.target => _targetBody(state),
      HandshakeUiStep.options => _optionsBody(state),
      HandshakeUiStep.confirm => _confirmBody(state),
      HandshakeUiStep.running || HandshakeUiStep.summary => const <UiNode>[],
    };
    return UiNode(type: 'screen', children: [_header(state), ...body]);
  }

  List<UiNode> _interfaceBody(HandshakeUiState state) {
    final backends =
        state.toolInfo?.availableBackends ?? const <HandshakeBackend>[];
    return [
      UiNode(
        type: 'section',
        props: {'title': 'Entorno'},
        children: [
          _info(
            'handshake.tools',
            'Herramientas',
            state.toolInfo?.summary ??
                (state.environmentKnown
                    ? 'Sin herramientas de captura'
                    : 'Comprobando…'),
          ),
          _info(
            'handshake.root',
            'Privilegios',
            state.isRoot ? 'root' : 'sin root',
          ),
          _info('handshake.backend', 'Backend', state.backend?.label ?? '—'),
          if (state.environmentError != null)
            _alert(
              'handshake.environment.error',
              state.environmentError!,
              severity: 'error',
            ),
          if (state.environmentKnown && !state.isRoot)
            _alert(
              'handshake.root.warning',
              'La captura necesita root. Ejecuta la app como root en la Pi; '
                  'sin privilegios el escaneo y la captura fallarán.',
              severity: 'warning',
            ),
          if (state.interfacesError != null)
            _alert(
              'handshake.interfaces.error',
              state.interfacesError!,
              severity: 'error',
            ),
        ],
      ),
      UiNode(
        type: 'section',
        props: {'title': 'Backend de captura'},
        children: [
          if (backends.isEmpty)
            const UiNode(
              id: 'handshake.backends.empty',
              type: 'text',
              props: {'text': 'Sin backends de captura disponibles.'},
            )
          else
            _list('handshake.backends', _backendItems(state)),
        ],
      ),
      if (state.step != HandshakeUiStep.environment)
        UiNode(
          type: 'section',
          props: {'title': 'Interfaz WiFi'},
          children: [
            if (state.interfacesLoading)
              const UiNode(
                id: 'handshake.interfaces.loading',
                type: 'progress',
                props: {'label': 'Buscando interfaces', 'indeterminate': true},
              ),
            if (state.interfaces.isEmpty && !state.interfacesLoading)
              const UiNode(
                id: 'handshake.interfaces.empty',
                type: 'text',
                props: {'text': 'No hay interfaces WiFi detectadas.'},
              ),
            _list('handshake.interfaces', _interfaceItems(state)),
          ],
        ),
      UiNode(
        type: 'actions',
        children: [
          _button(
            'handshake.env.retry',
            'Reintentar entorno',
            event: 'handshake.env.retry',
            enabled: !state.scanning,
          ),
          _button(
            'handshake.interfaces.refresh',
            'Actualizar interfaces',
            event: 'handshake.interfaces.refresh',
            enabled: !state.scanning,
          ),
          _button(
            'handshake.next',
            'Siguiente',
            event: 'handshake.next',
            style: 'primary',
            enabled: state.backend != null && state.config.hasInterface,
          ),
        ],
      ),
    ];
  }

  List<UiNode> _targetBody(HandshakeUiState state) {
    return [
      UiNode(
        type: 'section',
        props: {'title': 'Red objetivo'},
        children: [
          _info(
            'handshake.target.interface',
            'Interfaz',
            state.config.interfaceName.isEmpty
                ? '—'
                : state.config.interfaceName,
          ),
          _info(
            'handshake.target.backend',
            'Backend',
            state.backend?.label ?? '—',
          ),
          _info(
            'handshake.target.selected',
            'Selección',
            _targetLabel(state.config.targets),
          ),
          if (state.scanning)
            const UiNode(
              id: 'handshake.scan.progress',
              type: 'progress',
              props: {'label': 'Buscando redes', 'indeterminate': true},
            ),
          if (state.scanError != null)
            _alert('handshake.scan.error', state.scanError!, severity: 'error'),
        ],
      ),
      UiNode(
        type: 'section',
        props: {'title': 'Redes detectadas'},
        children: [
          if (state.accessPoints.isEmpty && !state.scanning)
            const UiNode(
              id: 'handshake.aps.empty',
              type: 'text',
              props: {'text': 'Todavía no hay redes. Inicia un escaneo.'},
            ),
          _list('handshake.aps', _accessPointItems(state)),
        ],
      ),
      UiNode(
        type: 'actions',
        children: [
          _button(
            'handshake.scan',
            'Escanear redes',
            event: 'handshake.scan',
            enabled:
                !state.scanning &&
                state.backend != null &&
                state.config.hasInterface,
          ),
          _button(
            'handshake.scan.stop',
            'Detener escaneo',
            event: 'handshake.scan.stop',
            enabled: state.scanning,
          ),
          _button(
            'handshake.clear',
            'Todas las redes',
            event: 'handshake.clear',
            enabled: state.config.targets.isNotEmpty,
          ),
        ],
      ),
      UiNode(
        type: 'actions',
        children: [
          _button('handshake.back', 'Atrás', event: 'handshake.back'),
          _button(
            'handshake.next',
            'Siguiente',
            event: 'handshake.next',
            style: 'primary',
            enabled: state.backend != null && state.config.hasInterface,
          ),
        ],
      ),
    ];
  }

  List<UiNode> _optionsBody(HandshakeUiState state) {
    return [
      UiNode(
        type: 'section',
        props: {'title': 'Opciones'},
        children: [
          _boolField(
            'handshake.passive',
            'Captura pasiva',
            state.config.passive,
          ),
          if (state.config.targets.isEmpty)
            const UiNode(
              id: 'handshake.stopFirst.disabled',
              type: 'text',
              props: {
                'text':
                    'Con «Todas las redes» no hay auto-stop: la captura sigue '
                    'hasta que la detengas o venza la duración. Seleccioná una '
                    'o más redes para habilitarlo.',
              },
            )
          else
            _boolField(
              'handshake.stopFirst',
              'Parar al primer handshake',
              state.config.stopAfterFirstHandshake,
            ),
          _intField(
            'handshake.duration',
            'Duración (minutos, 0 = sin límite)',
            state.config.durationMinutes,
            min: 0,
            max: 120,
          ),
          if (state.config.targets.isEmpty &&
              (state.config.durationMinutes == 0 ||
                  state.config.durationMinutes < 15))
            const UiNode(
              id: 'handshake.duration.recommendation',
              type: 'text',
              props: {
                'text':
                    'Para un barrido global se recomienda una duración de '
                    '15-20 minutos; con menos tiempo es probable que no se '
                    'capture ningún handshake.',
              },
            ),
          _enumField('handshake.band', 'Banda', state.config.band.name, [
            for (final band in HandshakeBand.values) (band.name, band.label),
          ]),
          if (state.effectiveBand != null)
            _info(
              'handshake.band.effective',
              'Banda efectiva',
              state.effectiveBand!.label,
            ),
          if (!state.config.passive &&
              state.config.targets.isEmpty &&
              state.backend == HandshakeBackend.airmon)
            _alert(
              'handshake.band.noDeauth',
              'Con airmon-ng y «Todas las redes» no se enviarán '
                  'desautenticaciones; la captura será pasiva. Seleccioná una '
                  'red concreta para forzar el handshake.',
              severity: 'warning',
            ),
        ],
      ),
      UiNode(
        type: 'actions',
        children: [
          _button('handshake.back', 'Atrás', event: 'handshake.back'),
          _button(
            'handshake.next',
            'Siguiente',
            event: 'handshake.next',
            style: 'primary',
          ),
        ],
      ),
    ];
  }

  List<UiNode> _confirmBody(HandshakeUiState state) {
    return [
      UiNode(
        type: 'section',
        props: {'title': 'Confirmar'},
        children: [
          _info(
            'handshake.confirm.interface',
            'Interfaz',
            state.config.interfaceName.isEmpty
                ? '—'
                : state.config.interfaceName,
          ),
          _info(
            'handshake.confirm.backend',
            'Backend',
            state.backend?.label ?? '—',
          ),
          _info(
            'handshake.confirm.targets',
            'Redes',
            _targetLabel(state.config.targets),
          ),
          _info(
            'handshake.confirm.options',
            'Opciones',
            _optionsLabel(state.config),
          ),
          if (state.environmentKnown && !state.isRoot)
            _alert(
              'handshake.confirm.root',
              'La captura necesita root. Sin privilegios el escaneo y la '
                  'captura fallarán.',
              severity: 'warning',
            ),
          if (state.environmentError != null)
            _alert(
              'handshake.confirm.environment',
              state.environmentError!,
              severity: 'error',
            ),
        ],
      ),
      UiNode(
        type: 'actions',
        children: [
          _button('handshake.back', 'Atrás', event: 'handshake.back'),
          _button(
            'handshake.start',
            'Iniciar captura',
            event: 'handshake.start',
            style: 'primary',
            enabled:
                state.backend != null &&
                state.config.hasInterface &&
                state.isRoot &&
                !state.scanning,
          ),
        ],
      ),
    ];
  }

  UiNode _runningRoot(HandshakeUiState state) {
    final finishing = state.phase == HandshakeUiPhase.finishing;
    final injection = state.injectionStatus;
    return UiNode(
      type: 'screen',
      children: [
        _header(state, subtitle: finishing ? 'Finalizando' : 'Capturando'),
        if (injection != null && injection.isWarning)
          _alert(
            'handshake.injection.status',
            injection.message,
            severity: injection.phase == HandshakeInjectionPhase.unavailable
                ? 'error'
                : 'warning',
          ),
        UiNode(
          type: 'section',
          props: {'title': 'Captura'},
          children: [
            _info(
              'handshake.phase',
              'Estado',
              finishing ? 'Finalizando' : 'Capturando',
            ),
            _info('handshake.stats', 'Métricas', _statsText(state.stats)),
            if (state.effectiveBand != null)
              _info(
                'handshake.band.effective',
                'Banda efectiva',
                state.effectiveBand!.label,
              ),
            _info(
              'handshake.elapsed',
              'Duración',
              _formatDuration(state.elapsed ?? Duration.zero),
            ),
            if (state.conversionError != null)
              _alert(
                'handshake.conversion.error',
                state.conversionError!,
                severity: 'error',
              ),
            if (state.historyError != null)
              _alert(
                'handshake.history.error',
                state.historyError!,
                severity: 'error',
              ),
          ],
        ),
        UiNode(
          id: 'handshake.console',
          type: 'console',
          props: {'lines': state.lines, 'max': maxLines},
        ),
        UiNode(
          type: 'actions',
          children: [
            _button(
              'handshake.stop',
              'Detener',
              event: 'handshake.stop',
              style: 'danger',
              enabled: !finishing,
            ),
          ],
        ),
      ],
    );
  }

  UiNode _summaryRoot(HandshakeUiState state) {
    final conversion = state.conversion;
    final networks = conversion?.networks ?? const <HandshakeNetwork>[];
    final shown = networks.length > maxDetailNetworks
        ? maxDetailNetworks
        : networks.length;
    return UiNode(
      type: 'screen',
      children: [
        _header(state, subtitle: 'Resultado'),
        UiNode(
          type: 'section',
          props: {'title': 'Resultado'},
          children: [
            _info(
              'handshake.outcome',
              'Resultado',
              handshakeOutcomeLabel(state.outcome),
            ),
            _info(
              'handshake.summary.duration',
              'Duración',
              _formatDuration(state.elapsed ?? Duration.zero),
            ),
            _info(
              'handshake.summary.interface',
              'Interfaz',
              state.config.interfaceName.isEmpty
                  ? '—'
                  : state.config.interfaceName,
            ),
            _info(
              'handshake.summary.target',
              'Red',
              _targetLabel(state.config.targets),
            ),
          ],
        ),
        UiNode(
          type: 'section',
          props: {'title': 'Conversión'},
          children: [
            _info(
              'handshake.summary.hashes',
              'Hashes',
              '${conversion?.hashCount ?? 0}',
            ),
            _info(
              'handshake.summary.eapol',
              'EAPOL',
              '${conversion?.eapolCount ?? 0}',
            ),
            _info(
              'handshake.summary.pmkid',
              'PMKID',
              '${conversion?.pmkidCount ?? 0}',
            ),
            if (networks.isEmpty && conversion == null)
              const UiNode(
                id: 'handshake.summary.networks.empty',
                type: 'text',
                props: {'text': 'Sin redes convertidas.'},
              ),
            for (var index = 0; index < shown; index++)
              _info(
                'handshake.summary.network.$index',
                networks[index].ssid.trim().isEmpty
                    ? '(red oculta)'
                    : _truncate(networks[index].ssid, maxSsidLength),
                '${networks[index].bssid} · '
                    '${networks[index].hashCount} hashes',
              ),
            if (state.conversionError != null)
              _alert(
                'handshake.summary.conversion-error',
                state.conversionError!,
                severity: 'error',
              ),
          ],
        ),
        if (state.hashPath != null || state.rawCapturePath != null)
          UiNode(
            id: 'handshake.summary.section',
            type: 'section',
            props: {'title': 'Archivos'},
            children: [
              if (state.hashPath != null)
                _info(
                  'handshake.hashPath',
                  'Hashes',
                  state.hashPath!,
                  mono: true,
                ),
              if (state.rawCapturePath != null)
                _info(
                  'handshake.rawCapturePath',
                  'Captura cruda',
                  state.rawCapturePath!,
                  mono: true,
                ),
            ],
          ),
        UiNode(
          type: 'section',
          props: {'title': 'Historial'},
          children: [
            _info(
              'handshake.history',
              'Guardado',
              state.historySaved ? 'Sí' : 'No',
            ),
            if (state.historyError != null)
              _alert(
                'handshake.history.error',
                state.historyError!,
                severity: 'error',
              ),
            if (state.managementMessage != null)
              _alert(
                'handshake.management',
                state.managementMessage!,
                severity: 'info',
              ),
          ],
        ),
        UiNode(
          type: 'actions',
          children: [
            _button(
              'handshake.new',
              'Nueva captura',
              event: 'handshake.new',
              style: 'primary',
            ),
            _button(
              'handshake.edit',
              'Volver a confirmar',
              event: 'handshake.edit',
            ),
            _button(
              'handshake.restore',
              'Restaurar interfaz managed',
              event: 'handshake.restore',
            ),
          ],
        ),
      ],
    );
  }

  UiNode _header(HandshakeUiState state, {String? subtitle}) {
    final (label, number) = switch (state.step) {
      HandshakeUiStep.environment => ('Entorno', 1),
      HandshakeUiStep.interface => ('Adaptador', 1),
      HandshakeUiStep.target => ('Red objetivo', 2),
      HandshakeUiStep.options => ('Opciones', 3),
      HandshakeUiStep.confirm => ('Confirmar', 4),
      HandshakeUiStep.running => ('Captura', null),
      HandshakeUiStep.summary => ('Resultado', null),
    };
    return UiNode(
      type: 'header',
      props: {
        'title': title,
        'subtitle': subtitle ?? label,
        'step': ?number,
        'steps': ?(number == null ? null : 4),
      },
    );
  }

  List<Map<String, Object?>> _backendItems(HandshakeUiState state) {
    final backends =
        state.toolInfo?.availableBackends ?? const <HandshakeBackend>[];
    return [
      for (final backend in backends)
        {
          'title': backend.label,
          'subtitle': backend.description,
          'value': backend.name,
          'selected': state.backend == backend,
          'action': {'type': 'event', 'event': 'handshake.backend'},
        },
    ];
  }

  List<Map<String, Object?>> _interfaceItems(HandshakeUiState state) {
    return [
      for (final item in state.interfaces)
        {
          'title': item.name,
          'subtitle': item.summary,
          'value': item.name,
          'selected': item.name == state.config.interfaceName,
          'action': {'type': 'event', 'event': 'handshake.interface'},
        },
    ];
  }

  List<Map<String, Object?>> _accessPointItems(HandshakeUiState state) {
    final selected = state.selectedBssids;
    return [
      for (final accessPoint in state.accessPoints)
        {
          'title': _truncate(accessPoint.displayName, maxSsidLength),
          'subtitle': accessPoint.summary,
          'value': accessPoint.bssid,
          'selected': selected.contains(accessPoint.bssid),
          'action': {'type': 'event', 'event': 'handshake.ap'},
        },
    ];
  }

  UiNode _list(String id, List<Map<String, Object?>> items) {
    return UiNode(id: id, type: 'list', props: {'items': items});
  }

  UiNode _info(String id, String label, String value, {bool mono = false}) {
    return UiNode(
      id: id,
      type: 'info',
      props: {'label': label, 'value': value, 'mono': mono},
    );
  }

  UiNode _alert(String id, String message, {String severity = 'error'}) {
    return UiNode(
      id: id,
      type: 'alert',
      props: {'severity': severity, 'message': message},
    );
  }

  UiNode _button(
    String id,
    String label, {
    required String event,
    String style = 'secondary',
    bool enabled = true,
  }) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': style, 'enabled': enabled},
      action: UiAction(type: 'event', event: event),
    );
  }

  UiNode _boolField(String id, String label, bool value) {
    return UiNode(
      id: id,
      type: 'field',
      props: {'kind': 'bool', 'label': label, 'value': value},
      action: const UiAction(type: 'event', event: 'handshake.change'),
    );
  }

  UiNode _intField(String id, String label, int value, {int? min, int? max}) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'integer',
        'label': label,
        'value': value,
        'min': ?min,
        'max': ?max,
      },
      action: const UiAction(type: 'event', event: 'handshake.change'),
    );
  }

  UiNode _enumField(
    String id,
    String label,
    String value,
    List<(String, String)> choices,
  ) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'enum',
        'label': label,
        'value': value,
        'choices': [
          for (final choice in choices)
            {'value': choice.$1, 'label': choice.$2},
        ],
      },
      action: const UiAction(type: 'event', event: 'handshake.change'),
    );
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  UiReduceResult _invalid(HandshakeUiState state) {
    return UiReduceResult(
      state: state,
      error: const InvalidOperation('invalid_event'),
    );
  }

  T? _byName<T extends Enum>(List<T> values, Object? raw) {
    if (raw is! String) return null;
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }

  int? _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  String _targetLabel(List<WifiAccessPoint> targets) {
    return switch (targets.length) {
      0 => 'Todas las redes',
      1 => targets.first.displayName,
      _ => '${targets.length} redes',
    };
  }

  String _optionsLabel(HandshakeConfig config) {
    final parts = <String>[
      config.passive ? 'Pasiva' : 'Activa',
      if (config.targets.isNotEmpty && config.stopAfterFirstHandshake)
        config.targets.length == 1
            ? 'Parar al primer handshake'
            : 'Parar al primer handshake (solo con una red objetivo)',
      config.durationMinutes == 0
          ? 'Sin límite'
          : '${config.durationMinutes} min',
      config.band.label,
    ];
    return parts.join(' · ');
  }

  String _statsText(HandshakeStats stats) {
    return 'APs ${stats.accessPoints} · Clientes ${stats.clients} · '
        'EAPOL ${stats.eapol} · PMKID ${stats.pmkid}';
  }

  Duration? _elapsedUntil(HandshakeUiState state, DateTime now) {
    final startedAt = state.startedAt;
    if (startedAt == null) return null;
    final value = now.difference(startedAt);
    return value.isNegative ? Duration.zero : value;
  }

  String _message(AppError error) {
    const messages = <String, String>{
      'hcxdumptool_not_found':
          'Falta hcxdumptool (proyecto separado de hcxtools). '
          'Instálalo y reintenta.',
      'hcxpcapngtool_not_found':
          'Falta hcxpcapngtool (paquete hcxtools). Instálalo y reintenta.',
      'hcx_version_unrecognized':
          'No se pudo reconocer la versión de hcxdumptool.',
      'hcx_environment_failed': 'No se pudo comprobar el entorno de captura.',
      'hcx_privilege_check_failed': 'No se pudieron comprobar los privilegios.',
      'wireless_interfaces_failed':
          'No se pudieron listar las interfaces WiFi. ¿Está instalado iw?',
      'hcx_scan_start_failed':
          'No se pudo iniciar el escaneo. ¿El adaptador está ocupado?',
      'hcx_capture_start_failed':
          'No se pudo iniciar la captura. ¿El adaptador soporta monitor mode?',
      'hcx_conversion_failed':
          'La captura terminó, pero no se pudieron convertir los hashes.',
      'hcx_output_prepare_failed':
          'No se pudo preparar la carpeta de capturas.',
      'hcx_version_unsupported': 'Versión de hcxdumptool no soportada.',
      'no_capture_backend':
          'No hay herramientas de captura instaladas. Instala hcxdumptool + '
          'hcxpcapngtool o airmon-ng + airodump-ng + hcxpcapngtool.',
      'airmon_scan_failed':
          'No se pudo escanear con iw. ¿Está el adaptador disponible?',
      'airmon_network_unavailable':
          'NetworkManager no está disponible. Iniciá el servicio '
          'NetworkManager y reintentá el escaneo.',
      'airmon_capture_start_failed':
          'No se pudo poner el adaptador en modo monitor con airmon-ng. '
          'Reintentá; si persiste, reiniciá la Pi para liberar el monitor '
          'colgado del driver.',
      'airmon_conversion_failed':
          'La captura airmon terminó, pero no se pudo convertir a .22000.',
      'handshake_history_save_failed':
          'La captura se completó, pero no se pudo guardar en el historial.',
      'interface_mode_unknown':
          'No se pudo leer el modo del adaptador. ¿Está ocupado por otra app?',
      'interface_restore_failed':
          'No se pudo volver al modo gestionado. Prueba a desconectar y '
          'conectar el adaptador.',
    };
    return messages[error.code] ??
        'No se pudo completar la operación (${error.code}).';
  }
}

String _shortTime(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  final second = local.second.toString().padLeft(2, '0');
  return '$hour:$minute:$second';
}

String _formatDuration(Duration duration) {
  final seconds = duration.inSeconds;
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  final restSeconds = seconds % 60;
  if (minutes < 60) {
    return '${minutes}m ${restSeconds.toString().padLeft(2, '0')}s';
  }
  final hours = minutes ~/ 60;
  final restMinutes = minutes % 60;
  return '${hours}h ${restMinutes.toString().padLeft(2, '0')}m';
}

String _truncate(String value, int max) {
  final normalized = value.trim();
  if (normalized.length <= max) return normalized;
  return '${normalized.substring(0, max - 1)}…';
}
