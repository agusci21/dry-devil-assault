import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/bettercap/i_port_probe.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/bettercap_ticker.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/i_bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/cancel_discovery/cancel_discovery_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/read_modules/read_modules_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/read_modules/read_modules_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/stop_engine/stop_engine_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/stop_engine/stop_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/i_bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/i_bettercap_nmap_assist_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/i_bettercap_plan_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/load_draft/load_draft_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/load_draft/load_draft_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/save_draft/save_draft_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/save_draft/save_draft_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/stop_plan/stop_plan_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/stop_plan/stop_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';

/// Coordina el panel Bettercap: motor, hosts, eventos y asistente de plan.
///
/// No habla con procesos, sockets ni Hive: solo usa los servicios inyectados y
/// reacciona a los streams del motor. `close()` libera timers y suscripciones
/// pero NUNCA detiene el motor; el coordinador de apagado del shell es quien lo
/// hace.
final class BettercapCubit extends Cubit<BettercapState> {
  BettercapCubit({
    required IBettercapEngineService engineService,
    required IBettercapPlanService planService,
    required IBettercapHistoryService historyService,
    IPortProbe? portProbe,
    ISettingsService? settingsService,
    IBettercapNmapAssistService? nmapAssistService,
    DateTime Function()? now,
    BettercapTimerFactory? timerFactory,
    this.batchWindow = BettercapConstants.eventBatchInterval,
    this.draftDebounce = const Duration(milliseconds: 500),
    this.tickInterval = const Duration(seconds: 1),
    this.discoveryRetryDelay = const Duration(seconds: 5),
    this.nmapAssistInterval = BettercapConstants.nmapAssistInterval,
  }) : _engineService = engineService,
       _planService = planService,
       _historyService = historyService,
       _portProbe = portProbe,
       _settingsService = settingsService,
       _nmapAssistService = nmapAssistService,
       _now = now ?? DateTime.now,
       _timerFactory = timerFactory ?? periodicBettercapTimer,
       super(const BettercapState.initial()) {
    _targetsBuffer = {...state.targetMacs};
    _allTargets = state.allTargets;
  }

  /// Ventana de agrupación de eventos antes de emitir a la UI.
  final Duration batchWindow;

  /// Espera tras la última edición del borrador antes de persistirlo.
  final Duration draftDebounce;

  /// Intervalo del contador de ejecución.
  final Duration tickInterval;

  /// Espera entre ciclos del descubrimiento permanente tras un fallo.
  ///
  /// Evita el bucle en vacío cuando `discoverHosts` falla de forma instantánea
  /// (p. ej. por throttle), que en la Pi Zero 2 W consume CPU sin utilidad.
  final Duration discoveryRetryDelay;

  /// Cadencia mínima entre ejecuciones de la ayuda Nmap.
  final Duration nmapAssistInterval;

  final IBettercapEngineService _engineService;
  final IBettercapPlanService _planService;
  final IBettercapHistoryService _historyService;
  final IPortProbe? _portProbe;
  final ISettingsService? _settingsService;
  final IBettercapNmapAssistService? _nmapAssistService;
  final DateTime Function() _now;
  final BettercapTimerFactory _timerFactory;

  StreamSubscription<BettercapEvent>? _eventSubscription;
  StreamSubscription<BettercapEngineNotice>? _noticeSubscription;
  Timer? _batchTimer;
  Timer? _draftTimer;
  Timer? _tickTimer;
  Timer? _discoveryRetry;

  List<BettercapHost> _hostBuffer = const [];
  final List<BettercapEvent> _eventBuffer = [];
  Set<String> _targetsBuffer = {};
  bool _allTargets = true;
  Map<String, int> _tagCounts = {};
  int _receivedTotal = 0;
  int _malformedTotal = 0;
  int _droppedTotal = 0;
  int _eventsSinceFlush = 0;
  int _eventSeq = 0;
  bool _batchScheduled = false;
  bool _hostsDirty = false;
  String? _hostNotice;
  bool _initialized = false;
  bool _discoveryLoop = false;
  bool _discoveryInFlight = false;
  bool _saveScheduled = false;

  NmapAssistLevel _nmapAssistLevel = NmapAssistLevel.defaultLevel;
  Map<String, BettercapHost> _nmapOverlay = {};
  bool _nmapAssistRunning = false;
  bool _nmapAssistUnavailable = false;
  DateTime? _lastNmapAssistAt;
  int _nmapAssistToken = 0;

  Set<int> _busyPorts = const {};

  /// Lista de puertos ocupados usada por la validación del plan.
  Set<int> get busyPorts => _busyPorts;

  /// Reloj inyectable, expuesto para vistas que muestren marcas de tiempo.
  DateTime now() => _now();

  /// Carga interfaces, borrador, historial y puertos ocupados una sola vez.
  Future<void> initialize() async {
    if (_initialized || isClosed) return;
    _initialized = true;
    _emit(state.copyWith(busy: true, error: null, notice: null));

    final responses = await Future.wait<Object?>([
      _engineService.listInterfaces(const ListBettercapInterfacesInput()),
      _planService.loadDraft(const LoadBettercapDraftInput()),
      _historyService.listRuns(const ListBettercapRunsInput()),
    ]);
    if (isClosed) return;

    var interfaces = state.interfaces;
    var history = state.history;
    var draft = state.draft;
    AppError? error;

    switch (responses[0] as ListBettercapInterfacesOutput) {
      case ListBettercapInterfacesSuccess(interfaces: final values):
        interfaces = values;
      case ListBettercapInterfacesFailed(error: final failure):
        error = failure;
    }

    switch (responses[1] as LoadBettercapDraftOutput) {
      case LoadBettercapDraftSuccess(draft: final value):
        draft = value;
      case LoadBettercapDraftFailed(error: final failure):
        error ??= failure;
    }

    switch (responses[2] as ListBettercapRunsOutput) {
      case ListBettercapRunsSuccess(runs: final runs):
        history = runs;
      case ListBettercapRunsFailed(error: final failure):
        error ??= failure;
    }

    final settingsService = _settingsService;
    if (settingsService != null) {
      final settingsOutput = await settingsService.load(
        const LoadSettingsInput(),
      );
      if (isClosed) return;
      if (settingsOutput case LoadSettingsSuccess(settings: final settings)) {
        _nmapAssistLevel = settings.bettercapNmapAssistLevel;
      }
    }

    _busyPorts = await _probePorts(draft);
    if (isClosed) return;

    final selected = _pickInterface(interfaces, draft.interfaceName);
    if (selected != null && selected != draft.interfaceName) {
      draft = draft.copyWith(interfaceName: selected);
    }

    _emit(
      state.copyWith(
        interfaces: interfaces,
        selectedInterface: selected,
        draft: draft,
        exportEnabled: draft.exportEvents,
        history: history,
        busy: false,
        initialized: true,
        error: error,
      ),
    );
  }

  /// Recarga el nivel de ayuda Nmap tras un cambio en Ajustes.
  ///
  /// El cubit vive entre features, así que este método aplica el nivel nuevo
  /// sin reiniciar la app: cancela la asistencia en curso, retira el overlay
  /// anterior y, si el nivel no es `off` y el motor está listo, relanza la
  /// ayuda de inmediato.
  Future<void> refreshOperatorSettings() async {
    final settingsService = _settingsService;
    if (settingsService == null || isClosed) return;
    final output = await settingsService.load(const LoadSettingsInput());
    if (isClosed) return;
    if (output is! LoadSettingsSuccess) return;
    final level = output.settings.bettercapNmapAssistLevel;
    if (level == _nmapAssistLevel) return;

    _nmapAssistLevel = level;
    _cancelNmapAssist(clearOverlay: true);
    _nmapAssistUnavailable = false;
    _lastNmapAssistAt = null;
    _emitMergedHosts();
    if (_nmapAssistLevel != NmapAssistLevel.off) {
      _maybeRunNmapAssist();
    }
  }

  void selectView(BettercapView view) {
    if (state.view == view) return;
    _emit(state.copyWith(view: view, notice: null));
  }

  void nextView() {
    final next = BettercapView
        .values[(state.view.index + 1) % BettercapView.values.length];
    selectView(next);
  }

  void previousView() {
    final previous =
        BettercapView.values[(state.view.index +
                BettercapView.values.length -
                1) %
            BettercapView.values.length];
    selectView(previous);
  }

  /// Cambia de interfaz y limpia objetivos (RF-09).
  void selectInterface(String name) {
    if (name == state.selectedInterface) return;
    _cancelNmapAssist(clearOverlay: true);
    final draft = state.draft.copyWith(interfaceName: name);
    _targetsBuffer = {};
    _allTargets = true;
    _emit(
      state.copyWith(
        selectedInterface: name,
        draft: draft,
        targetMacs: const {},
        allTargets: true,
        notice: null,
      ),
    );
    _scheduleDraftSave();
  }

  /// Vuelve a listar interfaces conservando la selección si sigue viva.
  Future<void> refreshInterfaces() async {
    if (isClosed) return;
    final output = await _engineService.listInterfaces(
      const ListBettercapInterfacesInput(),
    );
    if (isClosed) return;
    switch (output) {
      case ListBettercapInterfacesSuccess(interfaces: final interfaces):
        final selected = _pickInterface(interfaces, state.selectedInterface);
        final draft = state.draft.copyWith(interfaceName: selected);
        _emit(
          state.copyWith(
            interfaces: interfaces,
            selectedInterface: selected,
            draft: draft,
            error: null,
          ),
        );
      case ListBettercapInterfacesFailed(error: final error):
        _emit(state.copyWith(error: error, notice: _textFor(error)));
    }
  }

  /// Arranca el motor sobre la interfaz efectiva.
  Future<void> startEngine() async {
    if (state.busy || state.engine != null) return;
    final interfaceName = state.effectiveInterface;
    if (interfaceName == null || interfaceName.isEmpty) {
      _reject(const InvalidOperation('invalid_interface'));
      return;
    }

    _emit(
      state.copyWith(
        busy: true,
        enginePhase: BettercapEnginePhase.starting,
        error: null,
        notice: null,
      ),
    );

    final output = await _engineService.startEngine(
      StartBettercapEngineInput(interfaceName: interfaceName),
    );
    if (isClosed) return;

    switch (output) {
      case StartBettercapEngineSuccess(engine: final engine):
        _nmapAssistUnavailable = false;
        _lastNmapAssistAt = null;
        _nmapOverlay = {};
        _subscribeEngine(engine);
        _emit(
          state.copyWith(
            engine: engine,
            enginePhase: BettercapEnginePhase.ready,
            busy: false,
            error: null,
            notice: null,
          ),
        );
        await refreshHosts(force: true);
        await _refreshModules();
        _startDiscoveryLoop();
      case StartBettercapEngineFailed(error: final error):
        _emit(
          state.copyWith(
            busy: false,
            enginePhase: _engineFailurePhase(error),
            error: error,
            notice: _textFor(error),
          ),
        );
    }
  }

  /// Detiene el motor y restaura los objetivos vacíos.
  Future<void> stopEngine({
    BettercapStopReason reason = BettercapStopReason.manual,
  }) async {
    if (state.busy) return;
    if (state.engine == null &&
        state.enginePhase == BettercapEnginePhase.stopped) {
      return;
    }

    _cancelNmapAssist(clearOverlay: true);
    _stopDiscoveryLoop();

    _emit(
      state.copyWith(
        busy: true,
        enginePhase: BettercapEnginePhase.stopping,
        notice: null,
        error: null,
      ),
    );

    final output = await _engineService.stopEngine(
      StopBettercapEngineInput(reason: reason),
    );
    if (isClosed) return;

    _cancelEngineSubscriptions();
    _stopTick();

    switch (output) {
      case StopBettercapEngineSuccess(report: final report):
        final warning = report.restored
            ? null
            : BettercapExceptionTexts.textFor('bettercap_restore_failed');
        _targetsBuffer = {};
        _allTargets = true;
        _emit(
          state.copyWith(
            engine: null,
            enginePhase: BettercapEnginePhase.stopped,
            planPhase: state.planPhase == BettercapPlanPhase.idle
                ? BettercapPlanPhase.idle
                : BettercapPlanPhase.finished,
            plan: null,
            execution: null,
            busy: false,
            hostsLoading: false,
            targetMacs: const {},
            allTargets: true,
            restoreWarning: warning,
            notice: warning,
          ),
        );
        await loadHistory();
      case StopBettercapEngineFailed(error: final error):
        _emit(
          state.copyWith(
            busy: false,
            enginePhase: BettercapEnginePhase.failed,
            hostsLoading: false,
            error: error,
            notice: _textFor(error),
          ),
        );
    }
  }

  /// Detiene plan y motor en una sola operación.
  ///
  /// El repositorio del motor detiene primero el plan y luego el proceso; el
  /// cubit solo refleja el resultado.
  Future<void> stopAll() => stopEngine();

  /// Descubrimiento automático y permanente mientras el motor siga vivo.
  ///
  /// La cadencia la impone el propio servicio (ciclo de 15 s); el único timer
  /// propio es la espera de [discoveryRetryDelay] tras un fallo de
  /// descubrimiento.
  void _startDiscoveryLoop() {
    if (_discoveryLoop || !state.isEngineReady || isClosed) return;
    if (state.hosts.isEmpty) {
      _emit(state.copyWith(hostsLoading: true, hostsError: null));
    }
    _discoveryLoop = true;
    unawaited(_runDiscoveryLoop());
  }

  Future<void> _runDiscoveryLoop() async {
    while (_discoveryLoop && !isClosed && state.isEngineReady) {
      _discoveryInFlight = true;
      final output = await _engineService.discoverHosts(
        const DiscoverBettercapHostsInput(),
      );
      _discoveryInFlight = false;
      if (!_discoveryLoop || isClosed) break;

      switch (output) {
        case DiscoverBettercapHostsSuccess():
          await refreshHosts(force: true);
        case DiscoverBettercapHostsFailed(error: final error):
          _emit(state.copyWith(hostsError: error, hostsLoading: false));
          _scheduleDiscoveryRetry();
          return;
      }

      if (!_discoveryLoop || isClosed) break;
    }
  }

  /// Programa un nuevo ciclo de descubrimiento tras un fallo.
  ///
  /// No usa `_timerFactory` (periódica): es un único reintento diferido.
  void _scheduleDiscoveryRetry() {
    _discoveryRetry?.cancel();
    _discoveryRetry = Timer(discoveryRetryDelay, () {
      _discoveryRetry = null;
      if (!_discoveryLoop || isClosed) return;
      unawaited(_runDiscoveryLoop());
    });
  }

  void _stopDiscoveryLoop() {
    _discoveryLoop = false;
    _discoveryRetry?.cancel();
    _discoveryRetry = null;
    if (!_discoveryInFlight) return;
    _discoveryInFlight = false;
    unawaited(
      _engineService.cancelDiscovery(const CancelBettercapDiscoveryInput()),
    );
  }

  /// Lanza la ayuda Nmap si el motor y los ajustes lo permiten.
  ///
  /// Es un efecto de fondo: cualquier fallo deja el descubrimiento nativo
  /// intacto y solo muestra un aviso una vez.
  void _maybeRunNmapAssist() {
    final service = _nmapAssistService;
    if (service == null) return;
    if (_nmapAssistLevel == NmapAssistLevel.off) return;
    if (_nmapAssistRunning || _nmapAssistUnavailable) return;
    if (isClosed || !state.isEngineReady) return;

    final interfaceName = state.effectiveInterface;
    if (interfaceName == null || interfaceName.isEmpty) return;
    BettercapInterface? active;
    for (final candidate in state.interfaces) {
      if (candidate.name == interfaceName) {
        active = candidate;
        break;
      }
    }
    if (active == null || !_hasText(active.ipv4)) return;

    final now = _now();
    final last = _lastNmapAssistAt;
    if (last != null && now.difference(last) < nmapAssistInterval) return;

    final unnamedIps = <String>[
      for (final host in state.hosts)
        if (host.actionableIpv4 != null && !_hasText(host.hostname))
          host.actionableIpv4!,
    ];

    _lastNmapAssistAt = now;
    _nmapAssistToken++;
    _nmapAssistRunning = true;
    unawaited(
      _runNmapAssist(
        service: service,
        token: _nmapAssistToken,
        subnet: active.cidr,
        unnamedIps: unnamedIps,
      ),
    );
  }

  Future<void> _runNmapAssist({
    required IBettercapNmapAssistService service,
    required int token,
    required String subnet,
    required List<String> unnamedIps,
  }) async {
    final output = await service.run(
      RunNmapAssistInput(
        level: _nmapAssistLevel.value,
        subnet: subnet,
        unnamedIps: unnamedIps,
      ),
    );
    if (_nmapAssistToken != token) return;
    _nmapAssistRunning = false;
    if (isClosed || !state.isEngineReady) return;

    switch (output) {
      case RunNmapAssistSuccess(suggestions: final suggestions):
        _nmapOverlay = {
          for (final suggestion in suggestions)
            suggestion.mac: BettercapHost(
              mac: suggestion.mac,
              ipv4: suggestion.ipv4,
              hostname: suggestion.hostname,
              vendor: suggestion.vendor,
            ),
        };
        _emitMergedHosts();
      case RunNmapAssistFailed():
        final alreadyUnavailable = _nmapAssistUnavailable;
        _nmapAssistUnavailable = true;
        if (!alreadyUnavailable) {
          _emit(state.copyWith(notice: 'Ayuda Nmap no disponible'));
        }
    }
  }

  /// Publica la lista nativa fusionada con el overlay actual y poda objetivos.
  ///
  /// Se usa al terminar una asistencia y al recargar el nivel de operador,
  /// donde el overlay puede haber quedado vacío tras cancelar la asistencia.
  void _emitMergedHosts() {
    final merged = _mergedHosts(_hostBuffer);
    final alive = {for (final host in merged) host.mac};
    final targets = _allTargets
        ? _targetsBuffer
        : _targetsBuffer.intersection(alive);
    if (!_allTargets) _targetsBuffer = {...targets};
    _emit(
      state.copyWith(
        hosts: merged,
        hostsRevision: state.hostsRevision + 1,
        targetMacs: targets,
      ),
    );
  }

  void _cancelNmapAssist({bool clearOverlay = false}) {
    _nmapAssistToken++;
    _nmapAssistRunning = false;
    _lastNmapAssistAt = null;
    _nmapAssistService?.cancel();
    if (clearOverlay) _nmapOverlay = {};
  }

  /// Refresca la lista de hosts del motor.
  Future<void> refreshHosts({bool force = false}) async {
    if (isClosed) return;
    if (state.engine == null) return;
    _emit(state.copyWith(hostsLoading: state.hosts.isEmpty, hostsError: null));

    final output = await _engineService.refreshHosts(
      RefreshBettercapHostsInput(force: force),
    );
    if (isClosed) return;

    switch (output) {
      case RefreshBettercapHostsSuccess(hosts: final hosts):
        final previousIps = {
          for (final host in state.hosts) host.mac: host.ipv4,
        };
        final sortedNative = BettercapHost.sorted(hosts)
            .take(BettercapConstants.maxHosts)
            .toList(growable: false);
        final merged = _mergedHosts(sortedNative);
        final alive = {for (final host in merged) host.mac};
        final lost = state.targetMacs.where((mac) => !alive.contains(mac));
        String? lostNotice;
        for (final mac in lost) {
          final ipv4 = previousIps[mac];
          if (ipv4 != null && ipv4.isNotEmpty) {
            lostNotice = 'Objetivo ya no visible: $ipv4';
            break;
          }
        }
        _hostBuffer = sortedNative;
        _hostsDirty = false;
        final nextTargets = _allTargets
            ? _targetsBuffer
            : _targetsBuffer.intersection(alive);
        if (!_allTargets) _targetsBuffer = {...nextTargets};
        if (isClosed) return;
        _emit(
          state.copyWith(
            hosts: merged,
            hostsRevision: state.hostsRevision + 1,
            hostsLoading: false,
            hostsError: null,
            targetMacs: nextTargets,
            notice: lostNotice ?? state.notice,
          ),
        );
        _maybeRunNmapAssist();
      case RefreshBettercapHostsFailed(error: final error):
        if (isClosed) return;
        _emit(
          state.copyWith(
            hostsLoading: false,
            hostsError: error,
            notice: _textFor(error),
          ),
        );
    }
  }

  /// Marca o desmarca un host como objetivo.
  ///
  /// Con «todos» activo, tocar un host lo excluye: pasa a una selección
  /// explícita con el resto de hosts accionables. [selectAllTargets] vuelve a
  /// todos; [deselectAllTargets] quita la selección por completo. Nunca se
  /// vuelve a «todos» automáticamente.
  void toggleTarget(String mac) {
    BettercapHost? host;
    for (final candidate in state.hosts) {
      if (candidate.mac == mac) {
        host = candidate;
        break;
      }
    }
    if (host == null) return;

    if (_allTargets) {
      if (host.actionableIpv4 == null) return;
      _allTargets = false;
      _targetsBuffer = {
        for (final candidate in state.allTargetHosts)
          if (candidate.mac != mac) candidate.mac,
      };
      _emit(
        state.copyWith(
          targetMacs: {..._targetsBuffer},
          allTargets: false,
          error: null,
        ),
      );
      return;
    }

    if (_targetsBuffer.contains(mac)) {
      _targetsBuffer.remove(mac);
      _emit(
        state.copyWith(
          targetMacs: {..._targetsBuffer},
          allTargets: _allTargets,
          error: null,
        ),
      );
      return;
    }

    if (host.actionableIpv4 == null) return;

    if (_targetsBuffer.length >= BettercapConstants.maxTargets) {
      _reject(const InvalidOperation('targets_max'));
      return;
    }

    _targetsBuffer.add(mac);
    _emit(
      state.copyWith(
        targetMacs: {..._targetsBuffer},
        allTargets: _allTargets,
        error: null,
      ),
    );
  }

  /// Vuelve a «todos los objetivos»; no-op si ya estaba activo y vacío.
  void selectAllTargets() {
    if (_allTargets && _targetsBuffer.isEmpty && state.targetMacs.isEmpty) {
      return;
    }
    _allTargets = true;
    _targetsBuffer = {};
    _emit(state.copyWith(targetMacs: const {}, allTargets: true, notice: null));
  }

  /// Quita todos los objetivos (ni «todos» ni selección explícita).
  void deselectAllTargets() {
    if (!_allTargets && _targetsBuffer.isEmpty && state.targetMacs.isEmpty) {
      return;
    }
    _allTargets = false;
    _targetsBuffer = {};
    _emit(
      state.copyWith(targetMacs: const {}, allTargets: false, notice: null),
    );
  }

  void pauseEvents() {
    if (state.paused) return;
    _emit(state.copyWith(paused: true, pendingEvents: 0));
  }

  /// Reanuda la vista y publica todo lo acumulado durante la pausa.
  void resumeEvents() {
    if (!state.paused) return;
    final buffered = List<BettercapEvent>.unmodifiable(_eventBuffer);
    _emit(
      _withHostBuffer(
        state.copyWith(
          paused: false,
          pendingEvents: 0,
          events: buffered,
          eventsRevision: state.eventsRevision + 1,
          receivedEvents: _receivedTotal,
          malformedEvents: _malformedTotal,
          droppedEvents: _droppedTotal,
          tagCounts: Map.unmodifiable(_tagCounts),
          visibleFrom: state.follow ? 0 : state.visibleFrom,
        ),
      ),
    );
    _eventsSinceFlush = 0;
  }

  void clearEvents() {
    _eventBuffer.clear();
    _eventsSinceFlush = 0;
    _tagCounts = {};
    _receivedTotal = 0;
    _malformedTotal = 0;
    _droppedTotal = 0;
    _batchTimer?.cancel();
    _batchTimer = null;
    _batchScheduled = false;
    _emit(
      state.copyWith(
        events: const [],
        eventsRevision: state.eventsRevision + 1,
        receivedEvents: 0,
        tagCounts: const {},
        visibleFrom: 0,
        droppedEvents: 0,
        malformedEvents: 0,
        pendingEvents: 0,
        selectedEvent: null,
        follow: true,
      ),
    );
  }

  void setEventFilter(BettercapEventFilter filter) {
    if (state.filter == filter) return;
    _emit(state.copyWith(filter: filter, visibleFrom: 0, follow: true));
  }

  void followLatest() {
    _emit(state.copyWith(visibleFrom: 0, follow: true));
  }

  /// Muestra el bloque anterior de 120 eventos filtrados.
  void showPreviousEvents() {
    final filtered = state.events
        .where((event) => state.filter.matches(event.tag))
        .length;
    final maxVisibleFrom = filtered - BettercapConstants.eventsVisibleWindow;
    if (maxVisibleFrom <= 0 || state.visibleFrom >= maxVisibleFrom) return;
    final next = state.visibleFrom + BettercapConstants.eventsVisibleWindow;
    _emit(
      state.copyWith(
        visibleFrom: next > maxVisibleFrom ? maxVisibleFrom : next,
        follow: false,
      ),
    );
  }

  void selectEvent(BettercapEvent? event) {
    if (state.selectedEvent?.seq == event?.seq) return;
    _emit(state.copyWith(selectedEvent: event));
  }

  void updateDraft(BettercapPlanDraft draft) {
    if (!_canEditPlan) return;
    _emit(
      state.copyWith(
        draft: draft,
        exportEnabled: draft.exportEvents,
        planPhase: state.planPhase == BettercapPlanPhase.idle
            ? BettercapPlanPhase.configuring
            : state.planPhase,
        notice: null,
      ),
    );
    _scheduleDraftSave();
  }

  void toggleTechnique(BettercapTechnique technique) {
    if (!_canEditPlan) return;
    updateDraft(state.draft.toggleTechnique(technique));
  }

  void setExportEnabled(bool enabled) {
    if (!_canEditPlan) return;
    _emit(
      state.copyWith(
        exportEnabled: enabled,
        draft: state.draft.copyWith(exportEvents: enabled),
      ),
    );
    _scheduleDraftSave();
  }

  /// Valida el borrador y deja el plan congelado (o los errores) en el estado.
  Future<void> validatePlan() async {
    await _validatePlan();
  }

  /// Arranca el plan validado. Exige el motor listo.
  Future<void> startPlan() async {
    if (state.busy) return;
    if (!state.isEngineReady) {
      _reject(const InvalidOperation('engine_not_ready'));
      return;
    }

    _emit(state.copyWith(busy: true, error: null, notice: null));
    final plan = await _validatePlan();
    if (isClosed) return;
    if (plan == null) {
      _emit(state.copyWith(busy: false));
      return;
    }

    _emit(
      state.copyWith(
        busy: true,
        plan: plan,
        planPhase: BettercapPlanPhase.starting,
        elapsedSeconds: 0,
        error: null,
        notice: null,
      ),
    );

    final output = await _planService.startPlan(StartBettercapPlanInput(plan));
    if (isClosed) return;

    switch (output) {
      case StartBettercapPlanSuccess(execution: final execution):
        _startTick();
        _emit(
          state.copyWith(
            plan: execution.plan,
            execution: execution,
            planPhase: BettercapPlanPhase.running,
            enginePhase: BettercapEnginePhase.running,
            busy: false,
            elapsedSeconds: 0,
            error: null,
            notice: null,
          ),
        );
      case StartBettercapPlanFailed(error: final error):
        _emit(
          state.copyWith(
            busy: false,
            planPhase: BettercapPlanPhase.failed,
            enginePhase: BettercapEnginePhase.ready,
            error: error,
            notice: _textFor(error),
          ),
        );
    }
  }

  /// Detiene el plan y refleja el resultado de la restauración ARP.
  Future<void> stopPlan() async {
    if (state.busy) return;
    if (state.plan == null && state.execution == null) return;

    _stopTick();
    _emit(
      state.copyWith(
        busy: true,
        planPhase: BettercapPlanPhase.stopping,
        error: null,
        notice: null,
      ),
    );

    final output = await _planService.stopPlan(
      StopBettercapPlanInput(plan: state.plan),
    );
    if (isClosed) return;

    switch (output) {
      case StopBettercapPlanSuccess(report: final report):
        final warning = report.restored
            ? null
            : BettercapExceptionTexts.textFor('bettercap_restore_failed');
        _emit(
          state.copyWith(
            busy: false,
            planPhase: BettercapPlanPhase.finished,
            enginePhase: state.engine == null
                ? state.enginePhase
                : BettercapEnginePhase.ready,
            restoreWarning: warning,
            notice: warning,
          ),
        );
        await loadHistory();
      case StopBettercapPlanFailed(error: final error):
        _emit(
          state.copyWith(
            busy: false,
            planPhase: BettercapPlanPhase.failed,
            error: error,
            notice: _textFor(error),
          ),
        );
    }
  }

  /// Reinicia el plan cuando cambian los objetivos efectivos en pleno ataque.
  ///
  /// Bettercap no permite reconfigurar los objetivos en caliente: se detiene el
  /// plan (restaurando ARP) y se arranca de nuevo con la selección actual, de
  /// modo que el contador de tiempo vuelve a cero. Sin cambios es un no-op.
  Future<void> applyTargetChanges() async {
    if (state.busy || !state.isAttackActive) return;
    final plan = state.plan;
    if (plan == null) return;

    final planned = {for (final target in plan.targets) target.mac};
    final current = state.effectiveTargetMacs;
    if (planned.length == current.length && planned.containsAll(current)) {
      return;
    }

    await stopPlan();
    if (isClosed || state.error != null) return;
    await startPlan();
  }

  /// Recarga las últimas ejecuciones persistidas.
  Future<void> loadHistory() async {
    if (isClosed) return;
    final output = await _historyService.listRuns(
      const ListBettercapRunsInput(),
    );
    if (isClosed) return;
    switch (output) {
      case ListBettercapRunsSuccess(runs: final runs):
        _emit(state.copyWith(history: runs));
      case ListBettercapRunsFailed(error: final error):
        _emit(state.copyWith(error: error, notice: _textFor(error)));
    }
  }

  void setRestoreWarning(String? warning) {
    _emit(state.copyWith(restoreWarning: warning));
  }

  void clearNotice() {
    if (state.notice == null) return;
    _emit(state.copyWith(notice: null));
  }

  /// Avanza el contador de ejecución. Es público para tests deterministas.
  Future<void> tick() async {
    if (isClosed) return;
    if (state.planPhase != BettercapPlanPhase.running) return;
    _emit(state.copyWith(elapsedSeconds: state.elapsedSeconds + 1));
  }

  /// Libera timers y suscripciones sin cerrar el motor.
  void disposeResources() {
    _cancelNmapAssist(clearOverlay: true);
    _stopDiscoveryLoop();
    _cancelTimers();
    _cancelEngineSubscriptions();
  }

  @override
  Future<void> close() {
    disposeResources();
    return super.close();
  }

  bool get _planIsActive {
    return state.planPhase == BettercapPlanPhase.starting ||
        state.planPhase == BettercapPlanPhase.running ||
        state.planPhase == BettercapPlanPhase.stopping;
  }

  bool get _canEditPlan =>
      state.planPhase == BettercapPlanPhase.idle ||
      state.planPhase == BettercapPlanPhase.configuring ||
      state.planPhase == BettercapPlanPhase.finished ||
      state.planPhase == BettercapPlanPhase.failed;

  Future<BettercapPlan?> _validatePlan() async {
    if (isClosed) return null;
    final draft = state.draft.copyWith(interfaceName: state.effectiveInterface);
    final busy = await _probePorts(draft);
    if (isClosed) return null;
    _busyPorts = busy;

    final output = await _planService.validatePlan(
      ValidateBettercapPlanInput(
        draft: draft,
        hosts: _allTargets
            ? state.allTargetHosts
            : [
                for (final host in state.hosts)
                  if (_targetsBuffer.contains(host.mac)) host,
              ],
        implicitTargets: _allTargets,
        interfaces: state.interfaces,
        busyPorts: busy,
        gatewayAvailable: state.engine?.gatewayIpv4 != null,
        engineReady: state.isEngineReady,
        gatewayIpv4: state.engine?.gatewayIpv4,
      ),
    );
    if (isClosed) return null;

    switch (output) {
      case ValidateBettercapPlanSuccess(plan: final plan):
        _emit(
          state.copyWith(
            plan: plan,
            validationErrors: const [],
            planPhase: state.planPhase == BettercapPlanPhase.idle
                ? BettercapPlanPhase.configuring
                : state.planPhase,
            error: null,
            notice: null,
          ),
        );
        return plan;
      case ValidateBettercapPlanFailed(
        error: final error,
        errors: final errors,
      ):
        final all = errors.isEmpty ? <AppError>[error] : errors;
        _emit(
          state.copyWith(
            plan: null,
            validationErrors: all,
            notice: _textFor(all.first),
            error: null,
          ),
        );
        return null;
    }
  }

  Future<Set<int>> _probePorts(BettercapPlanDraft draft) async {
    final probe = _portProbe;
    if (probe == null) return const {};
    final ports = <int>{};
    if (draft.techniques.contains(BettercapTechnique.httpProxy)) {
      ports.add(draft.http.port);
    }
    if (draft.techniques.contains(BettercapTechnique.httpsProxy)) {
      ports.add(draft.https.port);
    }
    if (ports.isEmpty) return const {};
    return probe.busyPorts(ports);
  }

  void _subscribeEngine(BettercapEngine engine) {
    _cancelEngineSubscriptions();
    _eventSubscription = engine.events.listen(_onEvent);
    _noticeSubscription = engine.notices.listen(_onNotice);
  }

  void _onEvent(BettercapEvent event) {
    if (isClosed) return;
    if (event.seq > _eventSeq) _eventSeq = event.seq;
    _receivedTotal++;
    if (event.malformed) _malformedTotal++;

    final tag = event.tag.trim().isEmpty
        ? BettercapConstants.othersTag
        : event.tag;
    if (_tagCounts.containsKey(tag)) {
      _tagCounts[tag] = _tagCounts[tag]! + 1;
    } else if (_tagCounts.length < BettercapConstants.maxTags) {
      _tagCounts[tag] = 1;
    } else {
      final others = _tagCounts[BettercapConstants.othersTag] ?? 0;
      _tagCounts[BettercapConstants.othersTag] = others + 1;
    }

    _eventBuffer.add(event);
    if (_eventBuffer.length > BettercapConstants.eventsCapacity) {
      _eventBuffer.removeAt(0);
      _droppedTotal++;
    }
    _applyHostEvent(event);
    _eventsSinceFlush++;

    if (state.paused) {
      final next = state.copyWith(
        receivedEvents: _receivedTotal,
        malformedEvents: _malformedTotal,
        droppedEvents: _droppedTotal,
        tagCounts: Map.unmodifiable(_tagCounts),
        pendingEvents: state.pendingEvents + 1,
      );
      _emit(_withHostBuffer(next));
      return;
    }
    _scheduleBatch();
  }

  void _onNotice(BettercapEngineNotice notice) {
    if (isClosed) return;
    switch (notice) {
      case BettercapEventsConnected():
        _emit(
          state.copyWith(
            enginePhase: _planIsActive
                ? BettercapEnginePhase.running
                : BettercapEnginePhase.ready,
            notice: 'Eventos conectados',
          ),
        );
      case BettercapEventsDisconnected():
        _emit(
          state.copyWith(
            enginePhase: BettercapEnginePhase.degraded,
            notice: BettercapExceptionTexts.textFor(
              'bettercap_events_disconnected',
            ),
          ),
        );
      case BettercapEventsGap():
        _emit(state.copyWith(notice: 'Puede haber eventos faltantes'));
      case BettercapProcessExited(code: final code):
        _handleProcessExited(code);
      case BettercapDegraded():
        _emit(
          state.copyWith(
            enginePhase: BettercapEnginePhase.degraded,
            notice: BettercapExceptionTexts.textFor(
              'bettercap_events_disconnected',
            ),
          ),
        );
      case BettercapPlanAutoStopped(reason: final reason):
        _handlePlanAutoStopped(reason);
    }
  }

  void _handleProcessExited(int code) {
    _cancelNmapAssist(clearOverlay: true);
    _cancelEngineSubscriptions();
    _stopTick();
    _stopDiscoveryLoop();
    if (code == 0) {
      _emit(
        state.copyWith(
          engine: null,
          enginePhase: BettercapEnginePhase.stopped,
          planPhase: _planIsActive
              ? BettercapPlanPhase.finished
              : state.planPhase,
          busy: false,
          hostsLoading: false,
          notice: 'Motor detenido',
        ),
      );
    } else {
      _emit(
        state.copyWith(
          engine: null,
          enginePhase: BettercapEnginePhase.failed,
          planPhase: _planIsActive
              ? BettercapPlanPhase.failed
              : state.planPhase,
          busy: false,
          hostsLoading: false,
          error: const CouldNotExecute('bettercap_engine_lost'),
          notice: BettercapExceptionTexts.textFor('bettercap_engine_lost'),
        ),
      );
    }
    unawaited(loadHistory());
  }

  /// El repositorio es quien impone la auto-parada; aquí solo se refleja.
  ///
  /// Cualquier motivo distinto de `timeout` o `manual` puede haber dejado
  /// módulos sin restaurar, así que se activa el aviso persistente de ARP.
  void _handlePlanAutoStopped(BettercapStopReason reason) {
    _stopTick();
    final minutes = state.plan?.durationMinutes ?? state.draft.durationMinutes;
    final text = switch (reason) {
      BettercapStopReason.timeout =>
        'Plan detenido automáticamente ($minutes min)',
      BettercapStopReason.engineLost => BettercapExceptionTexts.textFor(
        'bettercap_engine_lost',
      ),
      _ => 'Plan detenido (${reason.label})',
    };
    final warning =
        reason == BettercapStopReason.timeout ||
            reason == BettercapStopReason.manual
        ? state.restoreWarning
        : BettercapExceptionTexts.textFor('bettercap_restore_failed');
    _emit(
      state.copyWith(
        planPhase: reason == BettercapStopReason.engineLost
            ? BettercapPlanPhase.failed
            : BettercapPlanPhase.finished,
        enginePhase: reason == BettercapStopReason.engineLost
            ? BettercapEnginePhase.failed
            : state.engine == null
            ? state.enginePhase
            : BettercapEnginePhase.ready,
        busy: false,
        notice: text,
        restoreWarning: warning,
      ),
    );
    unawaited(loadHistory());
  }

  void _applyHostEvent(BettercapEvent event) {
    final tag = event.tag;
    if (tag != 'endpoint.new' &&
        tag != 'endpoint.update' &&
        tag != 'endpoint.lost') {
      return;
    }
    final host = BettercapHost.fromJson(event.rawJson);
    if (host == null) return;

    if (tag == 'endpoint.lost') {
      _hostBuffer = [
        for (final current in _hostBuffer)
          if (current.mac != host.mac) current,
      ];
      _nmapOverlay.remove(host.mac);
      if (_targetsBuffer.remove(host.mac) && host.ipv4 != null) {
        _hostNotice = 'Objetivo ya no visible: ${host.ipv4}';
      }
    } else {
      final byMac = <String, BettercapHost>{
        for (final current in _hostBuffer) current.mac: current,
      };
      byMac[host.mac] = host;
      _hostBuffer = BettercapHost.sorted(byMac.values)
          .take(BettercapConstants.maxHosts)
          .toList(growable: false);
    }
    _hostsDirty = true;
  }

  BettercapState _withHostBuffer(BettercapState next) {
    if (!_hostsDirty) return next;
    _hostsDirty = false;
    final notice = _hostNotice;
    _hostNotice = null;
    final merged = _mergedHosts(_hostBuffer);
    final alive = {for (final host in merged) host.mac};
    final targets = _allTargets
        ? _targetsBuffer
        : _targetsBuffer.intersection(alive);
    if (!_allTargets) _targetsBuffer = {...targets};
    return next.copyWith(
      hosts: merged,
      hostsRevision: next.hostsRevision + 1,
      targetMacs: targets,
      notice: notice ?? next.notice,
    );
  }

  /// Combina un host nativo con una sugerencia Nmap: los datos nativos ganan.
  BettercapHost _applySuggestion(
    BettercapHost native,
    BettercapHost suggestion,
  ) {
    final suggestionIpv4 = BettercapHost.isValidIpv4(suggestion.ipv4)
        ? suggestion.ipv4
        : null;
    return BettercapHost(
      mac: native.mac,
      ipv4: native.actionableIpv4 ?? suggestionIpv4,
      ipv6: native.ipv6,
      hostname: _hasText(native.hostname)
          ? native.hostname
          : suggestion.hostname,
      alias: native.alias,
      vendor: _hasText(native.vendor) ? native.vendor : suggestion.vendor,
      firstSeen: native.firstSeen,
      lastSeen: native.lastSeen,
      meta: native.meta,
    );
  }

  /// Aplica el overlay de Nmap sobre la lista nativa y añade los hosts que solo
  /// vio Nmap. El resultado se ordena y se recorta a [BettercapConstants.maxHosts].
  List<BettercapHost> _mergedHosts(List<BettercapHost> native) {
    final byMac = <String, BettercapHost>{};
    for (final host in native) {
      final suggestion = _nmapOverlay[host.mac];
      byMac[host.mac] = suggestion == null
          ? host
          : _applySuggestion(host, suggestion);
    }
    for (final entry in _nmapOverlay.entries) {
      byMac.putIfAbsent(entry.key, () => entry.value);
    }
    return BettercapHost.sorted(byMac.values)
        .take(BettercapConstants.maxHosts)
        .toList(growable: false);
  }

  void _scheduleBatch() {
    if (_batchScheduled) return;
    _batchScheduled = true;
    _batchTimer = _timerFactory(batchWindow, _flushEvents);
  }

  void _flushEvents() {
    _batchTimer?.cancel();
    _batchTimer = null;
    _batchScheduled = false;
    if (isClosed) return;

    final filteredLength = _eventBuffer
        .where((event) => state.filter.matches(event.tag))
        .length;
    final maxVisibleFrom =
        filteredLength - BettercapConstants.eventsVisibleWindow;
    var visibleFrom = state.follow ? 0 : state.visibleFrom + _eventsSinceFlush;
    if (visibleFrom < 0) visibleFrom = 0;
    if (maxVisibleFrom <= 0) {
      visibleFrom = 0;
    } else if (visibleFrom > maxVisibleFrom) {
      visibleFrom = maxVisibleFrom;
    }
    _eventsSinceFlush = 0;

    _emit(
      _withHostBuffer(
        state.copyWith(
          events: List.unmodifiable(_eventBuffer),
          eventsRevision: state.eventsRevision + 1,
          receivedEvents: _receivedTotal,
          malformedEvents: _malformedTotal,
          droppedEvents: _droppedTotal,
          tagCounts: Map.unmodifiable(_tagCounts),
          visibleFrom: visibleFrom,
          pendingEvents: 0,
        ),
      ),
    );
  }

  void _scheduleDraftSave() {
    if (_saveScheduled) _draftTimer?.cancel();
    _saveScheduled = true;
    _draftTimer = _timerFactory(draftDebounce, () {
      _draftTimer?.cancel();
      _draftTimer = null;
      _saveScheduled = false;
      if (isClosed) return;
      unawaited(_saveDraft());
    });
  }

  Future<void> _saveDraft() async {
    final output = await _planService.saveDraft(
      SaveBettercapDraftInput(state.draft),
    );
    if (isClosed) return;
    if (output is SaveBettercapDraftFailed) {
      _emit(
        state.copyWith(error: output.error, notice: _textFor(output.error)),
      );
    }
  }

  Future<void> _refreshModules() async {
    final output = await _engineService.readModules(
      const ReadBettercapModulesInput(),
    );
    if (isClosed) return;
    if (output is! ReadBettercapModulesSuccess) return;
    final execution = state.execution;
    if (execution == null) return;
    _emit(
      state.copyWith(execution: execution.copyWith(modules: output.modules)),
    );
  }

  void _startTick() {
    _stopTick();
    _tickTimer = _timerFactory(tickInterval, () => unawaited(tick()));
  }

  void _stopTick() {
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  void _cancelTimers() {
    _batchTimer?.cancel();
    _batchTimer = null;
    _batchScheduled = false;
    _draftTimer?.cancel();
    _draftTimer = null;
    _saveScheduled = false;
    _stopTick();
  }

  void _cancelEngineSubscriptions() {
    _eventSubscription?.cancel();
    _noticeSubscription?.cancel();
    _eventSubscription = null;
    _noticeSubscription = null;
  }

  BettercapEnginePhase _engineFailurePhase(AppError error) {
    if (error.code == 'bettercap_unavailable') {
      return BettercapEnginePhase.missing;
    }
    if (error.code == 'bettercap_orphan' || error.code == 'engine_orphan') {
      return BettercapEnginePhase.orphan;
    }
    return BettercapEnginePhase.failed;
  }

  void _reject(AppError error) {
    _emit(
      state.copyWith(
        error: error,
        validationErrors: [error],
        notice: _textFor(error),
      ),
    );
  }

  String? _pickInterface(
    List<BettercapInterface> interfaces,
    String? preferred,
  ) {
    if (preferred != null && preferred.isNotEmpty) {
      for (final interface in interfaces) {
        if (interface.name == preferred) return interface.name;
      }
    }
    for (final interface in interfaces) {
      if (interface.isDefault) return interface.name;
    }
    return interfaces.isEmpty ? null : interfaces.first.name;
  }

  String _textFor(AppError error) =>
      BettercapExceptionTexts.textForError(error);

  void _emit(BettercapState next) {
    if (isClosed || next == state) return;
    emit(next);
  }
}

bool _hasText(String? value) => value != null && value.trim().isNotEmpty;
