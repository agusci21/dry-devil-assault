import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/i_load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/input/load_network_activity_input.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/output/load_network_activity_output.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status_notifier.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/services/command_builder/capture_command_builder.dart';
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

/// Coordinates discovery, the live capture, hash conversion and persistence.
final class HandshakeCubit extends Cubit<HandshakeState> {
  HandshakeCubit({
    required IHandshakeService service,
    required IHandshakeHistoryService historyService,
    required IHandshakeParser parser,
    required ILoadNetworkActivityUseCase networkActivityUseCase,
    CaptureCommandBuilderResolver builders =
        const CaptureCommandBuilderResolver(),
    this.elapsedTick = const Duration(seconds: 1),
    this.closeTimeout = const Duration(seconds: 10),
    String Function()? captureIdGenerator,
    DateTime Function()? clock,
    IAppLogger? logger,
  }) : _service = service,
       _historyService = historyService,
       _parser = parser,
       _networkActivityUseCase = networkActivityUseCase,
       _builders = builders,
       _captureIdGenerator = captureIdGenerator ?? _defaultCaptureId,
       _clock = clock ?? DateTime.now,
       _logger = logger ?? const NoopAppLogger(),
       super(const HandshakeState.initial());

  /// Keeps the event list bounded on the 512 MB target.
  static const int maxEvents = 200;

  /// Keeps the discovered AP list bounded on the 512 MB target.
  static const int maxAccessPoints = 100;

  /// Bounded wait for the scan pipes to deliver their tail after exit.
  static const Duration _scanDrainTimeout = Duration(milliseconds: 300);

  static const String _previewPath = '/tmp/dry_devil_captura.pcapng';

  final IHandshakeService _service;
  final IHandshakeHistoryService _historyService;
  final IHandshakeParser _parser;
  final ILoadNetworkActivityUseCase _networkActivityUseCase;
  final CaptureCommandBuilderResolver _builders;
  final String Function() _captureIdGenerator;
  final DateTime Function() _clock;
  final IAppLogger _logger;

  /// How often the elapsed counter is refreshed while capturing.
  final Duration elapsedTick;

  /// Maximum wait for the capture process to finish before disposing.
  final Duration closeTimeout;

  HandshakeSession? _session;
  HandshakeScanSession? _scanSession;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  StreamSubscription<String>? _scanStdoutSubscription;
  StreamSubscription<String>? _scanStderrSubscription;
  StreamSubscription<HandshakeConversion>? _liveHashSubscription;
  HandshakeInjectionStatusNotifier? _injectionListenable;
  HandshakeInjectionPhase? _lastInjectionPhase;
  String? _lastInjectionMessage;
  Timer? _elapsedTimer;
  final Set<String> _seenAccessPoints = <String>{};
  final Set<String> _seenClients = <String>{};
  final Set<String> _knownAccessPoints = <String>{};
  final Set<String> _targetHandshakes = <String>{};
  String? _scanLastError;
  String _activeCaptureId = '';
  bool _initialized = false;
  bool _starting = false;
  bool _finishing = false;
  bool _cancelled = false;
  bool _autoStopped = false;
  bool _scanStopped = false;
  bool _captureActive = false;
  Completer<void>? _closeCompleter;
  Completer<void>? _captureOutputDone;
  bool _captureStdoutDone = false;
  bool _captureStderrDone = false;
  bool _captureStreamError = false;

  static String _defaultCaptureId() =>
      DateTime.now().microsecondsSinceEpoch.toString();

  /// Checks tools/root once and lists the available WLAN interfaces.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    emit(state.copyWith(interfacesLoading: true));

    final environment = await _service.checkEnvironment(
      const CheckHandshakeEnvironmentInput(),
    );
    if (isClosed) return;
    switch (environment) {
      case CheckHandshakeEnvironmentSuccess(:final toolInfo, :final isRoot):
        final backend = toolInfo.hasAny
            ? toolInfo.availableBackends.first
            : null;
        emit(
          state.copyWith(
            environmentKnown: true,
            toolInfo: toolInfo,
            backend: backend,
            isRoot: isRoot,
            environmentError: toolInfo.hasAny
                ? null
                : _message(const CouldNotExecute('no_capture_backend')),
          ),
        );
      case CheckHandshakeEnvironmentFailed(:final error):
        emit(
          state.copyWith(
            environmentKnown: true,
            toolInfo: null,
            backend: null,
            environmentError: _message(error),
          ),
        );
    }
    await _loadInterfaces();
    await _loadNetworkActivity();
  }

  /// Re-runs the tool/privilege check (used by the retry action).
  Future<void> retryEnvironment() async {
    _initialized = false;
    await initialize();
  }

  /// Re-lists WLAN interfaces, for example after plugging a USB adapter.
  Future<void> refreshInterfaces() async {
    if (isClosed || state.interfacesLoading) return;
    emit(state.copyWith(interfacesLoading: true, interfacesError: null));
    await _loadInterfaces();
  }

  Future<void> _loadInterfaces() async {
    final interfaces = await _service.listInterfaces(
      const ListWirelessInterfacesInput(),
    );
    if (isClosed) return;
    switch (interfaces) {
      case ListWirelessInterfacesSuccess(:final interfaces):
        final selected = _pickInterface(interfaces, state.config);
        emit(
          _withCommand(
            state.copyWith(
              interfaces: interfaces,
              interfaceMode: selected?.mode ?? WirelessInterfaceMode.unknown,
              interfacesLoading: false,
              interfacesError: null,
              config: state.config.copyWith(interfaceName: selected?.name),
            ),
          ),
        );
      case ListWirelessInterfacesFailed(:final error):
        emit(
          state.copyWith(
            interfacesLoading: false,
            interfacesError: _message(error),
          ),
        );
    }
  }

  /// Refreshes the per-network activity index without blocking the caller.
  ///
  /// The calculation belongs to [ILoadNetworkActivityUseCase]; the cubit only
  /// stores the result. A failure keeps the previous index so the UI never
  /// breaks because the history could not be read.
  Future<void> _loadNetworkActivity() async {
    final output = await _networkActivityUseCase.execute(
      const LoadNetworkActivityInput(),
    );
    if (isClosed) return;
    switch (output) {
      case LoadNetworkActivitySuccess(:final index):
        emit(state.copyWith(networkActivity: index));
      case LoadNetworkActivityFailed(:final error):
        _logger.info(
          'handshake.network_activity_failed',
          'No se pudo cargar la actividad de red.',
          data: <String, Object?>{'error': error.code},
        );
    }
  }

  /// Applies a new configuration and rebuilds the command preview.
  void updateConfig(HandshakeConfig config) {
    if (state.phase != HandshakePhase.configuring) return;
    // La captura global no tiene un objetivo al que atribuir el handshake, así
    // que no puede detenerse sola. Si se limpian los objetivos, el toggle se
    // apaga en vez de quedar activo pero ignorado.
    final normalized = config.targets.isEmpty
        ? config.copyWith(stopAfterFirstHandshake: false)
        : config;
    final interfaceChanged =
        normalized.interfaceName != state.config.interfaceName;
    if (interfaceChanged) {
      _stopScanSession();
      _knownAccessPoints.clear();
      emit(
        _withCommand(
          state.copyWith(
            config: normalized.copyWith(target: null),
            accessPoints: const [],
            newAccessPointBssids: const {},
            scanError: null,
            scanning: false,
            managementMessage: null,
          ),
        ),
      );
      return;
    }
    emit(_withCommand(state.copyWith(config: normalized)));
  }

  void selectInterface(String name) {
    updateConfig(state.config.copyWith(interfaceName: name, targets: const []));
  }

  /// Switches the capture backend and discards the results of the previous one.
  void selectBackend(HandshakeBackend backend) {
    if (state.phase != HandshakePhase.configuring) return;
    final info = state.toolInfo;
    if (info == null || !info.availableBackends.contains(backend)) return;
    if (state.backend == backend) return;
    _stopScanSession();
    _knownAccessPoints.clear();
    emit(
      _withCommand(
        state.copyWith(
          backend: backend,
          config: state.config.copyWith(targets: const []),
          accessPoints: const [],
          newAccessPointBssids: const {},
          scanning: false,
          scanError: null,
          managementMessage: null,
        ),
      ),
    );
  }

  /// Adds or removes [accessPoint] from the current selection.
  ///
  /// An empty selection is the global capture; a non-empty one is a
  /// multi-target capture. The BSSID is the identity used to avoid duplicates.
  void selectAccessPoint(WifiAccessPoint accessPoint) {
    final targets = [...state.config.targets];
    final wasEmpty = targets.isEmpty;
    final index = targets.indexWhere(
      (target) => target.bssid == accessPoint.bssid,
    );
    if (index >= 0) {
      targets.removeAt(index);
    } else {
      targets.add(accessPoint);
    }
    updateConfig(
      state.config.copyWith(
        targets: targets,
        // Elegir la primera red activa el auto-stop: el operador ya declaró
        // cuál es el objetivo. Con la selección vacía o al agregar más redes
        // se respeta lo que el operador haya elegido.
        stopAfterFirstHandshake: targets.isEmpty
            ? false
            : (wasEmpty ? true : state.config.stopAfterFirstHandshake),
      ),
    );
  }

  /// Selects every network (global capture) by clearing the target list.
  void clearTargets() {
    updateConfig(state.config.copyWith(targets: const []));
  }

  bool isTargetSelected(String bssid) =>
      state.config.targets.any((target) => target.bssid == bssid);

  void setPassive(bool passive) {
    updateConfig(state.config.copyWith(passive: passive));
  }

  void setStopAfterFirstHandshake(bool value) {
    updateConfig(state.config.copyWith(stopAfterFirstHandshake: value));
  }

  void setDurationMinutes(int minutes) {
    final safe = minutes < 0 ? 0 : (minutes > 120 ? 120 : minutes);
    updateConfig(state.config.copyWith(durationMinutes: safe));
  }

  void setBand(HandshakeBand band) {
    updateConfig(state.config.copyWith(band: band));
  }

  void goToStep(HandshakeStep step) {
    if (state.phase != HandshakePhase.configuring) return;
    if (state.scanning) _stopScanSession();
    if (step != HandshakeStep.target) _stopScanSession();
    emit(state.copyWith(step: step, scanning: false));
    if (step == HandshakeStep.target || step == HandshakeStep.confirm) {
      unawaited(_loadNetworkActivity());
    }
  }

  void nextStep() {
    if (!state.canGoNext) return;
    if (state.scanning) _stopScanSession();
    final next = HandshakeStep.values[state.step.index + 1];
    emit(state.copyWith(step: next, scanning: false));
    if (next == HandshakeStep.target || next == HandshakeStep.confirm) {
      unawaited(_loadNetworkActivity());
    }
    if (next == HandshakeStep.target &&
        state.accessPoints.isEmpty &&
        state.config.hasInterface) {
      unawaited(startScan());
    }
  }

  void previousStep() {
    if (!state.hasPrevious || state.phase != HandshakePhase.configuring) return;
    _stopScanSession();
    final previous = HandshakeStep.values[state.step.index - 1];
    emit(state.copyWith(step: previous, scanning: false));
    if (previous == HandshakeStep.target || previous == HandshakeStep.confirm) {
      unawaited(_loadNetworkActivity());
    }
  }

  /// Starts the discovery on the selected interface with the chosen backend.
  Future<void> startScan() async {
    final backend = state.backend;
    if (state.scanning ||
        state.phase != HandshakePhase.configuring ||
        !state.config.hasInterface ||
        backend == null) {
      return;
    }
    _scanStopped = false;
    _scanLastError = null;
    _stopScanSubscriptions();
    emit(
      state.copyWith(
        scanning: true,
        accessPoints: const [],
        newAccessPointBssids: const {},
        scanError: null,
        managementMessage: null,
      ),
    );
    final output = await _service.scanAccessPoints(
      ScanAccessPointsInput(
        backend: backend,
        interfaceName: state.config.interfaceName,
      ),
    );
    if (isClosed) {
      if (output case ScanAccessPointsSuccess(:final session)) {
        session.stop();
      }
      return;
    }
    switch (output) {
      case ScanAccessPointsSuccess(:final session):
        if (_scanStopped) {
          session.stop();
        }
        final seeded = session.accessPoints.length > maxAccessPoints
            ? session.accessPoints.sublist(0, maxAccessPoints)
            : session.accessPoints;
        for (final accessPoint in seeded) {
          _knownAccessPoints.add(accessPoint.bssid);
        }
        emit(
          state.copyWith(
            interfaceMode: session.mode,
            accessPoints: seeded,
            newAccessPointBssids: {
              for (final accessPoint in seeded) accessPoint.bssid,
            },
          ),
        );
        _scanSession = session;
        // La sesión de descubrimiento termina por exitCode o stop; la ventana
        // la aplica el repositorio. Stream errors are ignored because the
        // process exit code is the single source of truth for the end of the
        // scan.
        final stdoutDone = Completer<void>();
        final stdoutSub = session.stdoutLines.listen(
          _onScanLine,
          onError: (Object _) {},
          onDone: stdoutDone.complete,
        );
        _scanStdoutSubscription = stdoutSub;
        final stderrDone = Completer<void>();
        final stderrSub = session.stderrLines.listen(
          _onScanStderr,
          onError: (Object _) {},
          onDone: stderrDone.complete,
        );
        _scanStderrSubscription = stderrSub;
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
          _finishScan(exitCode, session);
        }());
      case ScanAccessPointsFailed(:final error):
        emit(state.copyWith(scanning: false, scanError: _message(error)));
    }
  }

  /// Stops the discovery without discarding the APs already found.
  void stopScan() {
    if (!state.scanning) return;
    _scanStopped = true;
    _scanSession?.stop();
  }

  /// Starts the capture with the current configuration.
  Future<void> start() async {
    final backend = state.backend;
    if (!state.canExecute || backend == null || _starting) return;
    _starting = true;
    _finishing = false;
    _cancelled = false;
    _autoStopped = false;
    _detachInjectionStatus();
    _activeCaptureId = _captureIdGenerator();
    final config = state.config;
    final output = await _service.startCapture(
      StartHandshakeCaptureInput(
        backend: backend,
        config: config,
        captureId: _activeCaptureId,
      ),
    );
    if (isClosed) {
      _starting = false;
      return;
    }
    switch (output) {
      case StartHandshakeCaptureSuccess(:final session):
        _session = session;
        _captureActive = true;
        final now = _clock();
        emit(
          state.copyWith(
            phase: HandshakePhase.capturing,
            outcome: HandshakeOutcome.none,
            autoStopped: false,
            managementMessage: null,
            interfaceMode: WirelessInterfaceMode.monitor,
            command: _buildCommand(config, session.pcapngPath),
            effectiveBand: session.effectiveBand,
            events: const [],
            eventsTruncated: false,
            stats: const HandshakeStats(),
            exitCode: null,
            startedAt: now,
            finishedAt: null,
            elapsed: Duration.zero,
            conversion: null,
            conversionError: null,
            hashPath: session.hashPath,
            capturePath: session.pcapngPath,
            finishing: false,
            view: HandshakeResultView.events,
            historySaved: false,
            historyError: null,
          ),
        );
        _attachInjectionStatus(session);
        _seenAccessPoints.clear();
        _seenClients.clear();
        _targetHandshakes.clear();
        _startElapsedTimer();
        _captureOutputDone = Completer<void>();
        _captureStdoutDone = false;
        _captureStderrDone = false;
        _captureStreamError = false;
        _stdoutSubscription = session.stdoutLines.listen(
          _onCaptureLine,
          onError: (Object _) {
            _captureStreamError = true;
          },
          onDone: _markCaptureStdoutDone,
        );
        _stderrSubscription = session.stderrLines.listen(
          _onCaptureStderr,
          onError: (Object _) {
            _captureStreamError = true;
          },
          onDone: _markCaptureStderrDone,
        );
        final liveHashes = session.liveHashes;
        if (liveHashes != null) {
          _liveHashSubscription = liveHashes.listen(_onLiveHashes);
        }
        // Wait for the capture process to exit, not for its pipes to close.
        // airodump-ng/hcxdumptool keep stdout/stderr open while capturing; a
        // timeout on the streams would finish the capture after two seconds.
        unawaited(() async {
          try {
            final exitCode = await session.exitCode;
            await _captureOutputDone?.future.timeout(
              const Duration(seconds: 2),
              onTimeout: () {},
            );
            await _onCaptureExit(_captureStreamError ? -1 : exitCode);
          } on Object {
            await _onCaptureExit(-1);
          }
        }());
      case StartHandshakeCaptureFailed(:final error):
        final now = _clock();
        emit(
          state.copyWith(
            phase: HandshakePhase.finished,
            outcome: HandshakeOutcome.failed,
            autoStopped: false,
            managementMessage: null,
            effectiveBand: null,
            events: [
              HandshakeEvent(
                text: _message(error),
                kind: HandshakeEventKind.error,
                timestamp: now,
              ),
            ],
            stats: const HandshakeStats(errors: 1),
            finishedAt: now,
            elapsed: Duration.zero,
            finishing: false,
            view: HandshakeResultView.events,
          ),
        );
    }
    _starting = false;
  }

  /// Stops the running capture; conversion starts once the process exits.
  void stop() => _stopCapture(cancelled: true);

  void _stopCapture({required bool cancelled}) {
    if (state.phase != HandshakePhase.capturing) return;
    if (cancelled) _cancelled = true;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    emit(
      state.copyWith(
        phase: HandshakePhase.finishing,
        finishing: true,
        autoStopped: _autoStopped,
        elapsed: _elapsedUntil(_clock()) ?? state.elapsed,
      ),
    );
    _session?.stop();
  }

  /// Returns to the confirmation step keeping the chosen network.
  void edit() {
    _stopEverything();
    _autoStopped = false;
    emit(
      _withCommand(
        state.copyWith(
          phase: HandshakePhase.configuring,
          step: HandshakeStep.confirm,
          outcome: HandshakeOutcome.none,
          autoStopped: false,
          managementMessage: null,
          events: const [],
          eventsTruncated: false,
          stats: const HandshakeStats(),
          exitCode: null,
          startedAt: null,
          finishedAt: null,
          elapsed: null,
          conversion: null,
          conversionError: null,
          hashPath: null,
          capturePath: null,
          finishing: false,
          view: HandshakeResultView.events,
          historySaved: false,
          historyError: null,
        ),
      ),
    );
  }

  /// Resets the wizard to capture another network.
  void newCapture() {
    _stopEverything();
    _autoStopped = false;
    _knownAccessPoints.clear();
    final config = state.config.copyWith(target: null);
    emit(
      HandshakeState.initial().copyWith(
        environmentKnown: state.environmentKnown,
        toolInfo: state.toolInfo,
        backend: state.backend,
        isRoot: state.isRoot,
        environmentError: state.environmentError,
        interfaces: state.interfaces,
        interfacesLoading: false,
        interfacesError: state.interfacesError,
        config: config,
      ),
    );
    emit(_withCommand(state));
  }

  void showEvents() {
    if (state.phase != HandshakePhase.finished) return;
    emit(state.copyWith(view: HandshakeResultView.events));
  }

  void showSummary() {
    if (state.phase != HandshakePhase.finished) return;
    emit(state.copyWith(view: HandshakeResultView.summary));
  }

  /// Returns the adapter to managed mode and asks the network manager to
  /// reconnect it. Used by the contextual menu after a scan/capture.
  Future<void> reconnectInterface() async {
    if (!state.config.hasInterface ||
        state.phase == HandshakePhase.capturing ||
        state.phase == HandshakePhase.finishing ||
        state.scanning) {
      return;
    }
    emit(state.copyWith(managementMessage: null));
    final output = await _service.restoreManagedInterface(
      RestoreManagedInterfaceInput(state.config.interfaceName),
    );
    if (isClosed) return;
    switch (output) {
      case RestoreManagedInterfaceSuccess(:final result):
        await refreshInterfaces();
        if (isClosed) return;
        emit(
          state.copyWith(
            managementMessage: result.wasMonitor
                ? 'Adaptador restaurado a modo gestionado.'
                : 'El adaptador ya estaba en modo gestionado.',
            interfaceMode: WirelessInterfaceMode.managed,
          ),
        );
      case RestoreManagedInterfaceFailed(:final error):
        emit(state.copyWith(managementMessage: _message(error)));
    }
  }

  void _onScanLine(String line) {
    if (!state.scanning) return;
    final backend = state.backend;
    if (backend == null) return;
    final accessPoint = backend == HandshakeBackend.airmon
        ? _parser.parseNmcliScanLine(line)
        : _parser.parseScanLine(
            line,
            state.toolInfo?.hcx?.version ?? backend.hcxVersion!,
          );
    if (accessPoint == null) return;
    final isNew = !_knownAccessPoints.contains(accessPoint.bssid);
    if (isNew) _knownAccessPoints.add(accessPoint.bssid);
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
    emit(
      state.copyWith(
        accessPoints: list.length > maxAccessPoints
            ? list.sublist(0, maxAccessPoints)
            : list,
        newAccessPointBssids: isNew
            ? {...state.newAccessPointBssids, accessPoint.bssid}
            : state.newAccessPointBssids,
      ),
    );
  }

  void _onScanStderr(String line) {
    final event = _parser.parseStderrLine(line, _clock());
    if (event == null) return;
    _scanLastError = event.text;
  }

  void _finishScan(int exitCode, [HandshakeScanSession? session]) {
    if (isClosed || !state.scanning) return;
    if (session != null && !identical(_scanSession, session)) return;
    final current = _scanSession;
    _scanSession = null;
    _stopScanSubscriptions();
    current?.stop();
    String? error;
    if (!_scanStopped && state.accessPoints.isEmpty) {
      error =
          _scanLastError ??
          (exitCode == 0
              ? 'No se detectaron redes. Prueba otra banda o un adaptador '
                    'con monitor mode.'
              : 'El escaneo terminó con código $exitCode.');
    } else if (!_scanStopped && _scanLastError != null) {
      error = _scanLastError;
    }
    emit(state.copyWith(scanning: false, scanError: error));
    unawaited(refreshInterfaces());
  }

  void _onCaptureLine(String line) {
    if (state.phase != HandshakePhase.capturing) return;
    final backend = state.backend;
    if (backend == null) return;
    final version = backend == HandshakeBackend.airmon
        ? null
        : (state.toolInfo?.hcx?.version ?? backend.hcxVersion);
    final event = version == null
        ? _parser.parseAirmonCaptureLine(line, _clock())
        : _parser.parseCaptureLine(line, version, _clock());
    if (event == null) return;
    _addEvent(event);
  }

  void _onCaptureStderr(String line) {
    if (state.phase != HandshakePhase.capturing) return;
    final event = _parser.parseStderrLine(line, _clock());
    if (event == null) return;
    _addEvent(event);
  }

  /// Receives the best-effort probe of the growing airmon `.cap`.
  ///
  /// `_addEvent` already triggers the auto-stop; the final emit keeps the
  /// metrics in sync even when the phase moved to `finishing` because of it.
  void _onLiveHashes(HandshakeConversion conversion) {
    if (isClosed || !_captureActive || !conversion.hasHashes) return;
    final bssid = conversion.networks.isEmpty
        ? null
        : conversion.networks.first.bssid;
    if (conversion.eapolCount > state.stats.eapol) {
      _addEvent(
        HandshakeEvent(
          text: 'Handshake EAPOL detectado en vivo (${conversion.eapolCount})',
          kind: HandshakeEventKind.complete,
          timestamp: _clock(),
          bssid: bssid,
        ),
      );
    }
    if (conversion.pmkidCount > state.stats.pmkid) {
      _addEvent(
        HandshakeEvent(
          text: 'PMKID detectado en vivo (${conversion.pmkidCount})',
          kind: HandshakeEventKind.pmkid,
          timestamp: _clock(),
          bssid: bssid,
        ),
      );
    }
    if (isClosed) return;
    for (final network in conversion.networks) {
      _registerTargetHandshake(network.bssid);
    }
    _maybeAutoStop();
    if (isClosed) return;
    emit(
      state.copyWith(
        stats: state.stats.copyWith(
          eapol: conversion.eapolCount,
          pmkid: conversion.pmkidCount,
        ),
      ),
    );
  }

  /// Subscribes to the session injection notifier and publishes its status.
  ///
  /// The repository owns the notifier; the cubit only adds and removes its
  /// listener, never disposes it.
  void _attachInjectionStatus(HandshakeSession session) {
    _removeInjectionListener();
    final listenable = session.injectionStatus;
    if (listenable == null) {
      if (!isClosed && state.injectionStatus != null) {
        emit(state.copyWith(injectionStatus: null));
      }
      return;
    }
    _injectionListenable = listenable;
    listenable.addListener(_onInjectionStatusChanged);
    _onInjectionStatusChanged();
  }

  void _onInjectionStatusChanged() {
    final listenable = _injectionListenable;
    if (isClosed || listenable == null) return;
    final status = listenable.value;
    if (status.phase == _lastInjectionPhase &&
        status.message == _lastInjectionMessage) {
      return;
    }
    _lastInjectionPhase = status.phase;
    _lastInjectionMessage = status.message;
    emit(state.copyWith(injectionStatus: status));
    switch (status.phase) {
      case HandshakeInjectionPhase.retrying:
        _addEvent(
          HandshakeEvent(
            text: status.message,
            kind: HandshakeEventKind.warning,
            timestamp: _clock(),
          ),
        );
      case HandshakeInjectionPhase.passive:
        _addEvent(
          HandshakeEvent(
            text: status.message,
            kind: HandshakeEventKind.warning,
            timestamp: _clock(),
          ),
        );
      case HandshakeInjectionPhase.unavailable:
        _addEvent(
          HandshakeEvent(
            text: status.message,
            kind: HandshakeEventKind.error,
            timestamp: _clock(),
          ),
        );
      case HandshakeInjectionPhase.unknown:
      case HandshakeInjectionPhase.testing:
      case HandshakeInjectionPhase.active:
        break;
    }
  }

  void _removeInjectionListener() {
    _injectionListenable?.removeListener(_onInjectionStatusChanged);
    _injectionListenable = null;
    _lastInjectionPhase = null;
    _lastInjectionMessage = null;
  }

  /// Stops observing the session injection status without touching [phase].
  void _detachInjectionStatus() {
    final hadStatus =
        _injectionListenable != null || state.injectionStatus != null;
    _removeInjectionListener();
    if (!isClosed && hadStatus) {
      emit(state.copyWith(injectionStatus: null));
    }
  }

  void _addEvent(HandshakeEvent event) {
    if (isClosed || state.phase != HandshakePhase.capturing) return;
    final newAccessPoint =
        event.bssid != null && !_seenAccessPoints.contains(event.bssid);
    final newClient =
        event.client != null && !_seenClients.contains(event.client);
    // airodump-ng redraws the same physical table every second. Inventory
    // rows that add nothing new would flood the event list and the counters.
    final isInventory =
        event.kind == HandshakeEventKind.accessPoint ||
        event.kind == HandshakeEventKind.client;
    if (isInventory && !newAccessPoint && !newClient) return;
    if (event.bssid != null) _seenAccessPoints.add(event.bssid!);
    if (event.client != null) _seenClients.add(event.client!);
    final events = [...state.events, event];
    final truncated = state.eventsTruncated || events.length > maxEvents;
    if (events.length > maxEvents) {
      events.removeRange(0, events.length - maxEvents);
    }
    emit(
      state.copyWith(
        events: events,
        eventsTruncated: truncated,
        stats: state.stats.add(
          event,
          newAccessPoint: newAccessPoint,
          newClient: newClient,
        ),
      ),
    );
    if (event.isCapture ||
        event.kind == HandshakeEventKind.warning ||
        event.kind == HandshakeEventKind.error) {
      _logger.info(
        'handshake.event',
        event.text,
        data: <String, Object?>{
          'kind': event.kind.name,
          'bssid': event.bssid,
          'client': event.client,
        },
      );
    }
    final usable =
        event.kind == HandshakeEventKind.complete ||
        event.kind == HandshakeEventKind.pmkid;
    if (usable) {
      _registerTargetHandshake(event.bssid);
      _maybeAutoStop();
    }
  }

  /// Records a usable handshake only when its BSSID belongs to the selection.
  ///
  /// A global capture has no target to attribute it to, so it never stops by
  /// itself. With several targets the capture continues until every selected
  /// network has at least one EAPOL/PMKID.
  void _registerTargetHandshake(String? bssid) {
    if (bssid == null || state.config.targets.isEmpty) return;
    final normalized = _parser.normalizeBssid(bssid);
    final isSelected = state.config.targets.any(
      (target) => _parser.normalizeBssid(target.bssid) == normalized,
    );
    if (isSelected) _targetHandshakes.add(normalized);
  }

  bool get _allTargetsCaptured {
    final targets = state.config.targets;
    if (targets.isEmpty) return false;
    return targets.every(
      (target) =>
          _targetHandshakes.contains(_parser.normalizeBssid(target.bssid)),
    );
  }

  void _maybeAutoStop() {
    if (_autoStopped || isClosed || state.phase != HandshakePhase.capturing) {
      return;
    }
    if (!state.config.stopAfterFirstHandshake ||
        state.config.targets.isEmpty ||
        !_allTargetsCaptured) {
      return;
    }
    _autoStopped = true;
    _logger.info(
      'handshake.auto_stop',
      'Auto-stop: todos los objetivos tienen handshake.',
      data: <String, Object?>{
        'targets': state.config.targets.length,
        'captured': _targetHandshakes.length,
      },
    );
    _stopCapture(cancelled: false);
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(elapsedTick, (_) {
      if (isClosed || state.phase != HandshakePhase.capturing) return;
      final elapsed = _elapsedUntil(_clock()) ?? Duration.zero;
      emit(state.copyWith(elapsed: elapsed));
      final limit = state.config.durationMinutes;
      if (limit > 0 && elapsed.inSeconds >= limit * 60) stop();
    });
  }

  void _markCaptureStdoutDone() {
    _captureStdoutDone = true;
    _completeCaptureOutput();
  }

  void _markCaptureStderrDone() {
    _captureStderrDone = true;
    _completeCaptureOutput();
  }

  void _completeCaptureOutput() {
    final completer = _captureOutputDone;
    if (completer == null ||
        completer.isCompleted ||
        !_captureStdoutDone ||
        !_captureStderrDone) {
      return;
    }
    completer.complete();
  }

  Future<void> _onCaptureExit(int exitCode) async {
    if (isClosed || _finishing || !_captureActive) {
      _closeCompleter?.complete();
      return;
    }
    _finishing = true;
    _captureActive = false;
    _detachInjectionStatus();
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _cleanupCaptureSubscriptions();
    final session = _session!;
    if (state.backend == HandshakeBackend.airmon) {
      // airodump-ng may exit on its own; stop the optional aireplay companion.
      session.stop();
    }
    _session = null;
    final finishedAt = _clock();
    final elapsed = _elapsedUntil(finishedAt) ?? Duration.zero;
    // hcxdumptool with --exitoneapol exits with 0 by itself. The parser also
    // emits a complete event, but keep this fallback for the race where the
    // process closes before the line reaches the UI.
    if (!_autoStopped &&
        state.config.stopAfterFirstHandshake &&
        state.config.targets.length == 1 &&
        !_cancelled &&
        exitCode == 0) {
      // `--exitoneapol` only exists for a single target; this covers the race
      // where the process exits before the M1M2 line reaches the parser.
      _autoStopped = true;
      _targetHandshakes.add(
        _parser.normalizeBssid(state.config.targets.first.bssid),
      );
    }
    var outcome = _cancelled
        ? HandshakeOutcome.cancelled
        : _autoStopped
        ? HandshakeOutcome.completed
        : exitCode == 0
        ? HandshakeOutcome.completed
        : HandshakeOutcome.failed;

    emit(
      state.copyWith(
        phase: HandshakePhase.finishing,
        outcome: outcome,
        autoStopped: _autoStopped,
        exitCode: exitCode,
        finishedAt: finishedAt,
        elapsed: elapsed,
        finishing: true,
      ),
    );

    final targets = state.config.targets;
    final singleTarget = targets.length == 1 ? targets.first : null;
    final output = await _service.finishCapture(
      FinishHandshakeCaptureInput(
        backend: state.backend!,
        interfaceName: state.config.interfaceName,
        pcapngPath: session.pcapngPath,
        hashPath: session.hashPath,
        monitorInterface: session.monitorInterface,
        targetBssid: singleTarget?.bssid,
        canConvert: state.toolInfo?.convertToolVersion != null,
        keepRawCapture: _cancelled || outcome == HandshakeOutcome.failed,
      ),
    );
    if (isClosed) return;
    HandshakeConversion? conversion;
    String? conversionError;
    switch (output) {
      case FinishHandshakeCaptureSuccess(conversion: final result):
        conversion = result;
      case FinishHandshakeCaptureFailed(:final error):
        conversionError = _message(error);
        if (outcome == HandshakeOutcome.completed) {
          outcome = HandshakeOutcome.failed;
        }
    }

    emit(
      state.copyWith(
        conversion: conversion,
        conversionError: conversionError,
        outcome: outcome,
        autoStopped: _autoStopped,
        finishing: false,
        view: HandshakeResultView.summary,
      ),
    );

    final record = HandshakeRecord(
      id: _activeCaptureId,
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
    final saved = await _historyService.save(SaveHandshakeCaptureInput(record));
    if (isClosed) return;
    emit(
      state.copyWith(
        phase: HandshakePhase.finished,
        outcome: outcome,
        autoStopped: _autoStopped,
        finishing: false,
        view: HandshakeResultView.summary,
        historySaved: saved is SaveHandshakeCaptureSuccess,
        historyError: saved is SaveHandshakeCaptureFailed
            ? _message(saved.error)
            : null,
      ),
    );
    unawaited(_loadNetworkActivity());
    _finishing = false;
    _closeCompleter?.complete();
    unawaited(refreshInterfaces());
  }

  void _stopEverything() {
    _detachInjectionStatus();
    _captureActive = false;
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _session?.stop();
    _session = null;
    _scanSession?.stop();
    _scanSession = null;
    _cleanupCaptureSubscriptions();
    _stopScanSubscriptions();
  }

  void _stopScanSession() {
    _scanStopped = true;
    _scanSession?.stop();
    _scanSession = null;
    _stopScanSubscriptions();
  }

  void _cleanupCaptureSubscriptions() {
    unawaited(_stdoutSubscription?.cancel());
    unawaited(_stderrSubscription?.cancel());
    unawaited(_liveHashSubscription?.cancel());
    _stdoutSubscription = null;
    _stderrSubscription = null;
    _liveHashSubscription = null;
  }

  void _stopScanSubscriptions() {
    unawaited(_scanStdoutSubscription?.cancel());
    unawaited(_scanStderrSubscription?.cancel());
    _scanStdoutSubscription = null;
    _scanStderrSubscription = null;
  }

  /// Waits briefly for the scan pipes to close after the process exited.
  ///
  /// Presentation-only draining: it lets the last stderr line reach
  /// `_scanLastError` before `_finishScan` emits the idle state. The completion
  /// futures resolve as soon as each pipe closes; the timeout is only the
  /// safety net for a pipe that never closes.
  Future<void> _drainScanOutput(
    Completer<void> stdoutDone,
    Completer<void> stderrDone,
  ) async {
    try {
      await Future.wait([stdoutDone.future, stderrDone.future])
          .timeout(_scanDrainTimeout);
    } on Object {
      // The pipe may stay open; the scan still has to finish.
    }
  }

  Duration? _elapsedUntil(DateTime now) {
    final startedAt = state.startedAt;
    if (startedAt == null) return null;
    final value = now.difference(startedAt);
    return value.isNegative ? Duration.zero : value;
  }

  WirelessInterface? _pickInterface(
    List<WirelessInterface> interfaces,
    HandshakeConfig config,
  ) {
    if (interfaces.isEmpty) return null;
    for (final item in interfaces) {
      if (item.name == config.interfaceName) return item;
    }
    for (final item in interfaces) {
      if (item.monitorSupported) return item;
    }
    return interfaces.first;
  }

  HandshakeState _withCommand(HandshakeState base) {
    final builder = _builders.resolve(base.backend);
    final command = builder != null && base.config.hasInterface
        ? builder.buildCapture(base.config, _previewPath)
        : null;
    return base.copyWith(command: command);
  }

  HcxCommand? _buildCommand(HandshakeConfig config, String path) {
    final builder = _builders.resolve(state.backend);
    if (builder == null || !config.hasInterface) return null;
    return builder.buildCapture(config, path);
  }

  String _targetLabel(List<WifiAccessPoint> targets) {
    return switch (targets.length) {
      0 => 'Todas las redes',
      1 => targets.first.displayName,
      _ => '${targets.length} redes',
    };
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
          'Reintentá; si persiste, reiniciá el equipo para liberar el monitor '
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

  @override
  Future<void> close() async {
    _elapsedTimer?.cancel();
    if (_captureActive && _session != null) {
      final completer = Completer<void>();
      _closeCompleter = completer;
      _stopCapture(cancelled: true);
      await completer.future.timeout(closeTimeout, onTimeout: () {});
      _closeCompleter = null;
    }
    _stopEverything();
    return super.close();
  }
}
