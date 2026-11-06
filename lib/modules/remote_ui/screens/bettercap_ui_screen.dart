// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/i_bettercap_engine_service.dart';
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
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_patch.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

/// Vistas de la pantalla remota de Bettercap.
enum BettercapUiView {
  session('Sesión'),
  hosts('Hosts'),
  plan('Plan'),
  history('Historial');

  const BettercapUiView(this.label);

  final String label;
}

/// Estado mutable de la pantalla remota de Bettercap.
///
/// Vive en el `RemoteUiService`, no en un cubit, para que el daemon de control
/// pueda compilar y ejecutar la misma definición sin Flutter.
final class BettercapUiState {
  BettercapUiView view = BettercapUiView.session;
  bool initialized = false;
  bool busy = false;
  bool discovering = false;

  List<BettercapInterface> interfaces = <BettercapInterface>[];
  String? selectedInterface;
  BettercapPlanDraft draft = const BettercapPlanDraft();

  BettercapEngine? engine;
  BettercapEnginePhase enginePhase = BettercapEnginePhase.stopped;
  List<BettercapModuleState> modules = <BettercapModuleState>[];

  List<BettercapHost> hosts = <BettercapHost>[];
  Set<String> selectedMacs = <String>{};
  bool allTargets = true;
  int hostsPage = 0;

  AppError? error;
  String? notice;
  String? restoreWarning;

  BettercapPlan? plan;
  BettercapExecution? execution;
  BettercapPlanPhase planPhase = BettercapPlanPhase.idle;
  int elapsedSeconds = 0;
  List<String> planErrors = <String>[];

  List<BettercapRun> runs = <BettercapRun>[];

  Timer? _elapsedTimer;
  Timer? _draftTimer;
  int _discoveryToken = 0;
  int _planToken = 0;

  /// Interfaz efectiva: la elegida, la default, la primera o la del borrador.
  String? get effectiveInterface {
    final selected = selectedInterface;
    if (selected != null && selected.trim().isNotEmpty) return selected;
    for (final item in interfaces) {
      if (item.isDefault) return item.name;
    }
    if (interfaces.isNotEmpty) return interfaces.first.name;
    final draftInterface = draft.interfaceName?.trim();
    return draftInterface == null || draftInterface.isEmpty
        ? null
        : draftInterface;
  }

  /// Hosts que pueden formar parte de un plan (IPv4 válida).
  List<BettercapHost> get allTargetHosts => [
    for (final host in hosts)
      if (host.actionableIpv4 != null) host,
  ];

  /// Objetivos efectivos: todos los accionables o la selección explícita.
  List<BettercapHost> get effectiveTargetHosts {
    if (allTargets) return allTargetHosts;
    return [
      for (final host in hosts)
        if (selectedMacs.contains(host.mac)) host,
    ];
  }

  bool isTarget(BettercapHost host) => allTargets
      ? host.actionableIpv4 != null
      : selectedMacs.contains(host.mac);
}

/// Pantalla SDUI de Bettercap: sesión, hosts, plan e historial.
///
/// No importa Flutter ni el cubit: replica la lógica necesaria para que el
/// daemon `tool/control` sirva la misma pantalla de forma headless.
final class BettercapUiScreen implements IUiScreenDefinition {
  BettercapUiScreen({
    required IBettercapEngineService engine,
    required IBettercapPlanService plan,
    required IBettercapHistoryService history,
  }) : _engineService = engine,
       _planService = plan,
       _historyService = history;

  static const int _maxHosts = 200;
  static const int _maxRuns = 20;
  static const int _hostsPageSize = 10;
  static const int _maxPlanMinutes = 720;
  static const int _maxText = 80;
  static const Duration _draftDebounce = Duration(milliseconds: 500);

  final IBettercapEngineService _engineService;
  final IBettercapPlanService _planService;
  final IBettercapHistoryService _historyService;

  @override
  String get id => 'bettercap';

  @override
  String get title => 'Bettercap';

  @override
  Object createState() => BettercapUiState();

  @override
  Future<void> initialize(Object rawState) async {
    if (rawState is! BettercapUiState) return;
    final state = rawState;
    if (state.initialized) return;
    state.initialized = true;
    state
      ..busy = true
      ..error = null
      ..notice = null;

    // Start all three reads before awaiting so a slow box does not serialise
    // them.
    final interfacesFuture = _safeListInterfaces();
    final draftFuture = _safeLoadDraft();
    final runsFuture = _safeListRuns();
    final interfacesOutput = await interfacesFuture;
    final draftOutput = await draftFuture;
    final runsOutput = await runsFuture;

    AppError? failure;
    switch (interfacesOutput) {
      case ListBettercapInterfacesSuccess(interfaces: final values):
        state.interfaces = values;
      case ListBettercapInterfacesFailed(error: final error):
        failure = error;
    }
    switch (draftOutput) {
      case LoadBettercapDraftSuccess(draft: final value):
        state.draft = value;
      case LoadBettercapDraftFailed(error: final error):
        failure ??= error;
    }
    switch (runsOutput) {
      case ListBettercapRunsSuccess(runs: final values):
        state.runs = values.take(_maxRuns).toList(growable: false);
      case ListBettercapRunsFailed(error: final error):
        failure ??= error;
    }

    final selected = _pickInterface(
      state.interfaces,
      state.draft.interfaceName,
    );
    state.selectedInterface = selected;
    if (selected != null && selected != state.draft.interfaceName) {
      state.draft = state.draft.copyWith(interfaceName: selected);
    }
    state
      ..busy = false
      ..error = failure
      ..notice = failure == null ? null : _message(failure)
      ..view = BettercapUiView.session;
  }

  @override
  bool isBusy(Object rawState) {
    return rawState is BettercapUiState &&
        (rawState.busy || rawState.discovering);
  }

  @override
  UiScreen build(Object rawState) {
    final state = rawState as BettercapUiState;
    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          _header(state),
          _viewActions(state),
          _errorAlert(state),
          _noticeAlert(state),
          _restoreAlert(state),
          ...switch (state.view) {
            BettercapUiView.session => _sessionBody(state),
            BettercapUiView.hosts => _hostsBody(state),
            BettercapUiView.plan => _planBody(state),
            BettercapUiView.history => _historyBody(state),
          },
        ],
      ),
    );
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! BettercapUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;
    switch (event.event) {
      case 'bettercap.view':
        return _selectView(state, event);
      case 'bettercap.interface':
        return _selectInterface(state, event);
      case 'bettercap.interfaces.refresh':
        return _refreshInterfaces(state);
      case 'bettercap.engine.start':
        return _startEngine(state, context);
      case 'bettercap.engine.stop':
        return _stopEngine(state);
      case 'bettercap.discover':
        return _discover(state, context);
      case 'bettercap.hosts.refresh':
        return _refreshHosts(state);
      case 'bettercap.hosts.all':
        return _selectAllTargets(state);
      case 'bettercap.hosts.none':
        return _clearTargets(state);
      case 'bettercap.host.toggle':
        return _toggleTarget(state, event);
      case 'bettercap.hosts.prev':
        return _moveHostsPage(state, -1);
      case 'bettercap.hosts.next':
        return _moveHostsPage(state, 1);
      case 'bettercap.plan.change':
        return _changePlan(state, event);
      case 'bettercap.plan.validate':
        return _validateAction(state);
      case 'bettercap.plan.start':
        return _startPlan(state, context);
      case 'bettercap.plan.stop':
        return _stopPlan(state);
      case 'bettercap.history.refresh':
        return _refreshHistory(state);
      default:
        return _invalid(state);
    }
  }

  // ---------------------------------------------------------------------
  // Session
  // ---------------------------------------------------------------------

  Future<UiReduceResult> _refreshInterfaces(BettercapUiState state) async {
    if (state.busy) return UiReduceResult(state: state, screen: build(state));
    final output = await _safeListInterfaces();
    switch (output) {
      case ListBettercapInterfacesSuccess(interfaces: final values):
        final selected = _pickInterface(
          values,
          state.selectedInterface ?? state.draft.interfaceName,
        );
        state
          ..interfaces = values
          ..selectedInterface = selected
          ..draft = state.draft.copyWith(interfaceName: selected)
          ..error = null
          ..notice = null
          ..hostsPage = 0
          ..selectedMacs = <String>{}
          ..allTargets = true;
        _scheduleDraftSave(state);
      case ListBettercapInterfacesFailed(error: final error):
        state
          ..error = error
          ..notice = _message(error);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _selectInterface(BettercapUiState state, UiEvent event) {
    if (state.engine != null || state.busy) {
      return UiReduceResult(state: state, screen: build(state));
    }
    final value = event.value;
    if (value is! String) return _invalid(state);
    var exists = false;
    for (final item in state.interfaces) {
      if (item.name == value) {
        exists = true;
        break;
      }
    }
    if (!exists) return _invalid(state);
    if (state.selectedInterface != value) {
      state
        ..selectedInterface = value
        ..draft = state.draft.copyWith(interfaceName: value)
        ..selectedMacs = <String>{}
        ..allTargets = true
        ..hostsPage = 0
        ..error = null
        ..notice = null;
      _scheduleDraftSave(state);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _startEngine(
    BettercapUiState state,
    UiScreenContext context,
  ) async {
    if (state.busy || state.engine != null) {
      return UiReduceResult(state: state, screen: build(state));
    }
    final interfaceName = state.effectiveInterface;
    if (interfaceName == null || interfaceName.isEmpty) {
      state
        ..error = const InvalidOperation('invalid_interface')
        ..notice = _message(const InvalidOperation('invalid_interface'));
      return UiReduceResult(state: state, screen: build(state));
    }

    state
      ..busy = true
      ..enginePhase = BettercapEnginePhase.starting
      ..error = null
      ..notice = null;

    StartBettercapEngineOutput output;
    try {
      output = await _engineService.startEngine(
        StartBettercapEngineInput(interfaceName: interfaceName),
      );
    } catch (error) {
      output = StartBettercapEngineFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case StartBettercapEngineSuccess(engine: final engine):
        state
          ..engine = engine
          ..enginePhase = BettercapEnginePhase.ready
          ..modules = <BettercapModuleState>[]
          ..restoreWarning = null
          ..error = null
          ..notice = null
          ..busy = false;
        await _loadHosts(state, force: true);
        await _loadModules(state);
        _beginDiscovery(state, context);
      case StartBettercapEngineFailed(error: final error):
        state
          ..busy = false
          ..enginePhase = _engineFailurePhase(error)
          ..error = error
          ..notice = _message(error);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _stopEngine(BettercapUiState state) async {
    if (state.busy) return UiReduceResult(state: state, screen: build(state));
    if (state.engine == null &&
        state.enginePhase == BettercapEnginePhase.stopped) {
      return UiReduceResult(state: state, screen: build(state));
    }

    _cancelElapsed(state);
    state
      .._discoveryToken = state._discoveryToken + 1
      ..discovering = false
      ..busy = true
      ..enginePhase = BettercapEnginePhase.stopping
      ..error = null
      ..notice = null;

    StopBettercapEngineOutput output;
    try {
      output = await _engineService.stopEngine(
        const StopBettercapEngineInput(),
      );
    } catch (error) {
      output = StopBettercapEngineFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case StopBettercapEngineSuccess(report: final report):
        final warning = report.restored
            ? null
            : BettercapExceptionTexts.textFor('bettercap_restore_failed');
        state
          ..engine = null
          ..enginePhase = BettercapEnginePhase.stopped
          ..plan = null
          ..execution = null
          ..planPhase = BettercapPlanPhase.idle
          ..elapsedSeconds = 0
          ..modules = <BettercapModuleState>[]
          ..selectedMacs = <String>{}
          ..allTargets = true
          ..busy = false
          ..restoreWarning = warning
          ..notice = warning ?? 'Motor detenido'
          ..error = null;
        await _loadHistory(state);
      case StopBettercapEngineFailed(error: final error):
        state
          ..busy = false
          ..enginePhase = BettercapEnginePhase.failed
          ..error = error
          ..notice = _message(error);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _discover(
    BettercapUiState state,
    UiScreenContext context,
  ) async {
    if (state.engine == null) {
      const error = InvalidOperation('engine_not_ready');
      state
        ..error = error
        ..notice = _message(error);
      return UiReduceResult(state: state, screen: build(state));
    }
    if (state.discovering || state.busy) {
      return UiReduceResult(state: state, screen: build(state));
    }
    _beginDiscovery(state, context);
    return UiReduceResult(state: state, screen: build(state));
  }

  void _beginDiscovery(BettercapUiState state, UiScreenContext context) {
    if (state.engine == null || state.discovering) return;
    state.discovering = true;
    final token = state._discoveryToken = state._discoveryToken + 1;
    unawaited(_runDiscovery(state, context, token));
  }

  Future<void> _runDiscovery(
    BettercapUiState state,
    UiScreenContext context,
    int token,
  ) async {
    DiscoverBettercapHostsOutput output;
    try {
      output = await _engineService.discoverHosts(
        const DiscoverBettercapHostsInput(
          seconds: BettercapConstants.discoverySeconds,
        ),
      );
    } catch (error) {
      output = DiscoverBettercapHostsFailed(UnexpectedError('$error'));
    }
    if (token != state._discoveryToken) return;

    switch (output) {
      case DiscoverBettercapHostsSuccess(report: final report):
        final loaded = await _loadHosts(state, force: true);
        if (token != state._discoveryToken) return;
        if (loaded) {
          state
            ..error = null
            ..notice = 'Hosts visibles: ${report.found}';
        }
      case DiscoverBettercapHostsFailed(error: final error):
        state
          ..error = error
          ..notice = _message(error);
    }

    if (token != state._discoveryToken) return;
    state.discovering = false;
    context.emitScreen(build(state));
  }

  Future<UiReduceResult> _refreshHosts(BettercapUiState state) async {
    if (state.engine == null) {
      const error = InvalidOperation('engine_not_ready');
      state
        ..error = error
        ..notice = _message(error);
      return UiReduceResult(state: state, screen: build(state));
    }
    if (state.busy || state.discovering) {
      return UiReduceResult(state: state, screen: build(state));
    }
    await _loadHosts(state, force: true);
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<void> _loadModules(BettercapUiState state) async {
    ReadBettercapModulesOutput output;
    try {
      output = await _engineService.readModules(
        const ReadBettercapModulesInput(),
      );
    } catch (_) {
      return;
    }
    if (output is! ReadBettercapModulesSuccess) return;
    state.modules = output.modules;
  }

  // ---------------------------------------------------------------------
  // Hosts and targets
  // ---------------------------------------------------------------------

  Future<bool> _loadHosts(BettercapUiState state, {required bool force}) async {
    if (state.engine == null) return false;

    RefreshBettercapHostsOutput output;
    try {
      output = await _engineService.refreshHosts(
        RefreshBettercapHostsInput(force: force),
      );
    } catch (error) {
      output = RefreshBettercapHostsFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case RefreshBettercapHostsSuccess(hosts: final values):
        state
          ..hosts = values.take(_maxHosts).toList(growable: false)
          ..error = null;
        _pruneTargets(state);
        _clampHostsPage(state);
        return true;
      case RefreshBettercapHostsFailed(error: final error):
        state
          ..error = error
          ..notice = _message(error);
        return false;
    }
  }

  void _pruneTargets(BettercapUiState state) {
    if (state.allTargets) {
      state.selectedMacs = <String>{};
      return;
    }
    final alive = <String>{
      for (final host in state.hosts)
        if (host.actionableIpv4 != null) host.mac,
    };
    state.selectedMacs.retainAll(alive);
  }

  UiReduceResult _selectAllTargets(BettercapUiState state) {
    state
      ..allTargets = true
      ..selectedMacs = <String>{}
      ..error = null
      ..notice = null;
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _clearTargets(BettercapUiState state) {
    state
      ..allTargets = false
      ..selectedMacs = <String>{}
      ..error = null
      ..notice = null;
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _toggleTarget(BettercapUiState state, UiEvent event) {
    final value = event.value;
    if (value is! String) return _invalid(state);
    BettercapHost? host;
    for (final candidate in state.hosts) {
      if (candidate.mac == value) {
        host = candidate;
        break;
      }
    }
    if (host == null) {
      return UiReduceResult(state: state, screen: build(state));
    }

    if (state.allTargets) {
      if (host.actionableIpv4 == null) {
        return UiReduceResult(state: state, screen: build(state));
      }
      state
        ..allTargets = false
        ..selectedMacs = {
          for (final candidate in state.allTargetHosts)
            if (candidate.mac != host.mac) candidate.mac,
        }.take(BettercapConstants.maxTargets).toSet()
        ..error = null
        ..notice = null;
      return UiReduceResult(state: state, screen: build(state));
    }

    if (state.selectedMacs.contains(value)) {
      state.selectedMacs = <String>{...state.selectedMacs}..remove(value);
      state
        ..error = null
        ..notice = null;
      return UiReduceResult(state: state, screen: build(state));
    }

    if (host.actionableIpv4 == null) {
      return UiReduceResult(state: state, screen: build(state));
    }
    if (state.selectedMacs.length >= BettercapConstants.maxTargets) {
      const error = InvalidOperation('targets_max');
      state
        ..error = error
        ..notice = _message(error);
      return UiReduceResult(state: state, screen: build(state));
    }

    state.selectedMacs = <String>{...state.selectedMacs, value};
    state
      ..error = null
      ..notice = null;
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _moveHostsPage(BettercapUiState state, int delta) {
    final target = state.hostsPage + delta;
    final last = _lastHostsPage(state);
    if (target < 0 || target > last) {
      return UiReduceResult(state: state, screen: build(state));
    }
    state.hostsPage = target;
    return UiReduceResult(state: state, screen: build(state));
  }

  void _clampHostsPage(BettercapUiState state) {
    final last = _lastHostsPage(state);
    if (state.hostsPage < 0) state.hostsPage = 0;
    if (state.hostsPage > last) state.hostsPage = last;
  }

  int _lastHostsPage(BettercapUiState state) {
    if (state.hosts.isEmpty) return 0;
    return (state.hosts.length - 1) ~/ _hostsPageSize;
  }

  List<BettercapHost> _pageHosts(BettercapUiState state) {
    final start = state.hostsPage * _hostsPageSize;
    if (start >= state.hosts.length) return <BettercapHost>[];
    final end = start + _hostsPageSize;
    return state.hosts.sublist(
      start,
      end < state.hosts.length ? end : state.hosts.length,
    );
  }

  // ---------------------------------------------------------------------
  // Plan
  // ---------------------------------------------------------------------

  UiReduceResult _changePlan(BettercapUiState state, UiEvent event) {
    if (!_canEditPlan(state)) {
      return UiReduceResult(state: state, screen: build(state));
    }
    final node = event.node;
    if (node == null) return _invalid(state);
    final value = event.value;

    switch (node) {
      case 'bettercap.plan.duration':
        final minutes = _intValue(value);
        if (minutes == null) return _invalid(state);
        final clamped = minutes < 0
            ? 0
            : (minutes > _maxPlanMinutes ? _maxPlanMinutes : minutes);
        state.draft = state.draft.copyWith(durationMinutes: clamped);
      case 'bettercap.plan.export':
        if (value is! bool) return _invalid(state);
        state.draft = state.draft.copyWith(exportEvents: value);
      default:
        final technique = _techniqueForNode(node);
        if (technique == null) return _invalid(state);
        if (value is! bool) return _invalid(state);
        if (state.draft.isSelected(technique) != value) {
          state.draft = state.draft.toggleTechnique(technique);
        }
    }

    state
      ..plan = null
      ..planErrors = <String>[]
      ..error = null
      ..notice = null;
    if (state.planPhase == BettercapPlanPhase.idle ||
        state.planPhase == BettercapPlanPhase.finished ||
        state.planPhase == BettercapPlanPhase.failed) {
      state.planPhase = BettercapPlanPhase.configuring;
    }
    _scheduleDraftSave(state);
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _validateAction(BettercapUiState state) async {
    if (state.busy || state.discovering) {
      return UiReduceResult(state: state, screen: build(state));
    }
    if (state.engine == null) {
      const error = InvalidOperation('engine_not_ready');
      state
        ..error = error
        ..notice = _message(error);
      return UiReduceResult(state: state, screen: build(state));
    }
    state
      ..busy = true
      ..error = null
      ..notice = null;
    await _validate(state);
    state.busy = false;
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _startPlan(
    BettercapUiState state,
    UiScreenContext context,
  ) async {
    if (state.busy || state.discovering) {
      return UiReduceResult(state: state, screen: build(state));
    }
    if (state.engine == null) {
      const error = InvalidOperation('engine_not_ready');
      state
        ..error = error
        ..notice = _message(error);
      return UiReduceResult(state: state, screen: build(state));
    }

    state
      ..busy = true
      ..error = null
      ..notice = null;
    final plan = await _validate(state);
    if (plan == null) {
      state.busy = false;
      return UiReduceResult(state: state, screen: build(state));
    }

    state
      ..plan = plan
      ..planPhase = BettercapPlanPhase.starting
      ..elapsedSeconds = 0;

    StartBettercapPlanOutput output;
    try {
      output = await _planService.startPlan(StartBettercapPlanInput(plan));
    } catch (error) {
      output = StartBettercapPlanFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case StartBettercapPlanSuccess(execution: final value):
        state
          ..plan = value.plan
          ..execution = value
          ..planPhase = BettercapPlanPhase.running
          ..enginePhase = BettercapEnginePhase.running
          ..elapsedSeconds = 0
          ..busy = false
          ..error = null
          ..notice = null;
        _startElapsedTimer(state, context);
      case StartBettercapPlanFailed(error: final error):
        _cancelElapsed(state);
        state
          ..busy = false
          ..planPhase = BettercapPlanPhase.failed
          ..enginePhase = state.engine == null
              ? state.enginePhase
              : BettercapEnginePhase.ready
          ..error = error
          ..notice = _message(error);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<UiReduceResult> _stopPlan(BettercapUiState state) async {
    if (state.busy) return UiReduceResult(state: state, screen: build(state));
    if (state.plan == null && state.execution == null) {
      return UiReduceResult(state: state, screen: build(state));
    }

    _cancelElapsed(state);
    state
      ..busy = true
      ..planPhase = BettercapPlanPhase.stopping
      ..error = null
      ..notice = null;

    StopBettercapPlanOutput output;
    try {
      output = await _planService.stopPlan(
        StopBettercapPlanInput(plan: state.plan),
      );
    } catch (error) {
      output = StopBettercapPlanFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case StopBettercapPlanSuccess(report: final report):
        final warning = report.restored
            ? null
            : BettercapExceptionTexts.textFor('bettercap_restore_failed');
        state
          ..busy = false
          ..planPhase = BettercapPlanPhase.finished
          ..enginePhase = state.engine == null
              ? state.enginePhase
              : BettercapEnginePhase.ready
          ..execution = null
          ..restoreWarning = warning
          ..notice = warning
          ..error = null;
        await _loadHistory(state);
      case StopBettercapPlanFailed(error: final error):
        state
          ..busy = false
          ..planPhase = BettercapPlanPhase.failed
          ..error = error
          ..notice = _message(error);
    }
    return UiReduceResult(state: state, screen: build(state));
  }

  /// Valida el borrador y deja el plan congelado (o los errores) en el estado.
  Future<BettercapPlan?> _validate(BettercapUiState state) async {
    final draft = state.draft.copyWith(interfaceName: state.effectiveInterface);
    ValidateBettercapPlanOutput output;
    try {
      output = await _planService.validatePlan(
        ValidateBettercapPlanInput(
          draft: draft,
          hosts: state.effectiveTargetHosts,
          implicitTargets: state.allTargets,
          interfaces: state.interfaces,
          gatewayAvailable: true,
          engineReady: state.engine != null,
          gatewayIpv4: state.engine?.gatewayIpv4,
        ),
      );
    } catch (error) {
      output = ValidateBettercapPlanFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case ValidateBettercapPlanSuccess(plan: final plan):
        state
          ..draft = draft
          ..plan = plan
          ..planErrors = <String>[]
          ..error = null
          ..notice = null;
        if (state.planPhase == BettercapPlanPhase.idle) {
          state.planPhase = BettercapPlanPhase.configuring;
        }
        return plan;
      case ValidateBettercapPlanFailed(
        error: final error,
        errors: final errors,
      ):
        final all = errors.isEmpty ? <AppError>[error] : errors;
        final messages = [for (final item in all) _message(item)];
        state
          ..plan = null
          ..planErrors = messages
          ..error = null
          ..notice = messages.first;
        return null;
    }
  }

  void _startElapsedTimer(BettercapUiState state, UiScreenContext context) {
    _cancelElapsed(state);
    final token = state._planToken = state._planToken + 1;
    state._elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (token != state._planToken ||
          state.planPhase != BettercapPlanPhase.running) {
        return;
      }
      state.elapsedSeconds = state.elapsedSeconds + 1;
      if (state.view != BettercapUiView.plan) return;
      context.emitPatches([
        UiSetPatch(
          id: 'bettercap.plan.elapsed',
          path: 'value',
          value: _formatClock(state.elapsedSeconds),
        ),
      ]);
    });
  }

  void _cancelElapsed(BettercapUiState state) {
    state._planToken = state._planToken + 1;
    state._elapsedTimer?.cancel();
    state._elapsedTimer = null;
  }

  void _scheduleDraftSave(BettercapUiState state) {
    state._draftTimer?.cancel();
    state._draftTimer = Timer(_draftDebounce, () {
      state._draftTimer = null;
      unawaited(_persistDraft(state));
    });
  }

  Future<void> _persistDraft(BettercapUiState state) async {
    SaveBettercapDraftOutput output;
    try {
      output = await _planService.saveDraft(
        SaveBettercapDraftInput(state.draft),
      );
    } catch (error) {
      output = SaveBettercapDraftFailed(UnexpectedError('$error'));
    }
    switch (output) {
      case SaveBettercapDraftSuccess():
        return;
      case SaveBettercapDraftFailed(error: final error):
        state
          ..error = error
          ..notice = _message(error);
    }
  }

  // ---------------------------------------------------------------------
  // History
  // ---------------------------------------------------------------------

  Future<UiReduceResult> _refreshHistory(BettercapUiState state) async {
    await _loadHistory(state);
    return UiReduceResult(state: state, screen: build(state));
  }

  Future<void> _loadHistory(BettercapUiState state) async {
    ListBettercapRunsOutput output;
    try {
      output = await _historyService.listRuns(
        const ListBettercapRunsInput(limit: _maxRuns),
      );
    } catch (error) {
      output = ListBettercapRunsFailed(UnexpectedError('$error'));
    }

    switch (output) {
      case ListBettercapRunsSuccess(runs: final values):
        state.runs = values.take(_maxRuns).toList(growable: false);
      case ListBettercapRunsFailed(error: final error):
        state
          ..error = error
          ..notice = _message(error);
    }
  }

  // ---------------------------------------------------------------------
  // View switching
  // ---------------------------------------------------------------------

  UiReduceResult _selectView(BettercapUiState state, UiEvent event) {
    final view = _viewFromEvent(event);
    if (view == null) return _invalid(state);
    state
      ..view = view
      ..notice = null;
    return UiReduceResult(state: state, screen: build(state));
  }

  BettercapUiView? _viewFromEvent(UiEvent event) {
    final value = event.value;
    if (value is String) {
      for (final view in BettercapUiView.values) {
        if (view.name == value) return view;
      }
    }
    final node = event.node;
    if (node == null) return null;
    if (node.startsWith('bettercap.hosts.open-')) {
      final target = node.substring('bettercap.hosts.open-'.length);
      for (final view in BettercapUiView.values) {
        if (view.name == target) return view;
      }
    }
    final dot = node.lastIndexOf('.');
    final suffix = dot < 0 ? node : node.substring(dot + 1);
    for (final view in BettercapUiView.values) {
      if (view.name == suffix) return view;
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // Builders
  // ---------------------------------------------------------------------

  UiNode _header(BettercapUiState state) {
    return UiNode(
      type: 'header',
      props: {
        'title': title,
        'subtitle': '${state.view.label} · ${state.enginePhase.label}',
      },
    );
  }

  UiNode _viewActions(BettercapUiState state) {
    return UiNode(
      type: 'actions',
      children: [
        for (final view in BettercapUiView.values)
          _viewButton(view, active: state.view == view),
      ],
    );
  }

  UiNode _viewButton(BettercapUiView view, {required bool active}) {
    return UiNode(
      id: 'bettercap.view.${view.name}',
      type: 'button',
      props: {
        'label': active ? '${view.label} (activo)' : view.label,
        'style': active ? 'primary' : 'secondary',
        'enabled': true,
      },
      action: const UiAction(type: 'event', event: 'bettercap.view'),
    );
  }

  List<UiNode> _sessionBody(BettercapUiState state) {
    final active = state.engine;
    final activeInterface = _findInterface(
      state.interfaces,
      state.effectiveInterface,
    );
    final cidr = active?.cidr ?? activeInterface?.cidr;
    final gateway = active?.gatewayIpv4;
    final runningModules = [
      for (final module in state.modules)
        if (module.running) module.name,
    ];

    return [
      UiNode(
        type: 'section',
        props: {'title': 'Motor'},
        children: [
          _info('bettercap.engine.phase', 'Estado', state.enginePhase.label),
          _info(
            'bettercap.engine.interface',
            'Interfaz',
            state.effectiveInterface ?? '—',
            mono: true,
          ),
          if (cidr != null)
            _info('bettercap.engine.cidr', 'IP/CIDR', cidr, mono: true),
          if (gateway != null)
            _info('bettercap.engine.gateway', 'Gateway', gateway, mono: true),
          _info('bettercap.engine.hosts', 'Hosts', '${state.hosts.length}'),
          _info('bettercap.engine.plan', 'Plan', state.planPhase.label),
          if (runningModules.isNotEmpty)
            _info(
              'bettercap.engine.modules',
              'Módulos activos',
              _truncate(runningModules.join(', '), _maxText),
            ),
        ],
      ),
      if (state.discovering)
        const UiNode(
          id: 'bettercap.discovering',
          type: 'progress',
          props: {'label': 'Descubriendo hosts', 'indeterminate': true},
        ),
      UiNode(
        type: 'section',
        props: {'title': 'Interfaz de red'},
        children: [
          if (state.interfaces.isEmpty)
            const UiNode(
              id: 'bettercap.interfaces.empty',
              type: 'text',
              props: {'text': 'No hay interfaces disponibles.'},
            )
          else
            UiNode(
              id: 'bettercap.interfaces',
              type: 'list',
              props: {'items': _interfaceItems(state)},
            ),
        ],
      ),
      UiNode(
        type: 'actions',
        children: [
          _button(
            'bettercap.interfaces.refresh',
            'Actualizar interfaces',
            enabled: !state.busy && state.engine == null,
          ),
          _button(
            'bettercap.engine.start',
            'Iniciar motor',
            style: 'primary',
            enabled:
                !state.busy &&
                state.engine == null &&
                state.effectiveInterface != null,
          ),
          _button(
            'bettercap.engine.stop',
            'Detener motor',
            style: 'danger',
            enabled: !state.busy && state.engine != null,
          ),
          _button(
            'bettercap.discover',
            'Descubrir hosts',
            enabled: !state.busy && !state.discovering && state.engine != null,
          ),
          _button(
            'bettercap.hosts.refresh',
            'Actualizar hosts',
            enabled: !state.busy && !state.discovering && state.engine != null,
          ),
        ],
      ),
    ];
  }

  List<Map<String, Object?>> _interfaceItems(BettercapUiState state) {
    return [
      for (final item in state.interfaces)
        {
          'title': item.isDefault ? '${item.name} (default)' : item.name,
          'subtitle': _interfaceSubtitle(item),
          'value': item.name,
          'selected': item.name == state.effectiveInterface,
          'action': {'type': 'event', 'event': 'bettercap.interface'},
        },
    ];
  }

  String _interfaceSubtitle(BettercapInterface item) {
    final flags = <String>[
      if (item.isWireless) 'wifi',
      if (item.isMonitor) 'monitor',
    ];
    final suffix = flags.isEmpty ? '' : ' · ${flags.join(' · ')}';
    return _truncate('${item.cidr} · ${item.mac}$suffix', _maxText);
  }

  List<UiNode> _hostsBody(BettercapUiState state) {
    final page = _pageHosts(state);
    final last = _lastHostsPage(state);
    final targets = state.effectiveTargetHosts.length;
    return [
      UiNode(
        id: 'bettercap.hosts.count',
        type: 'text',
        props: {
          'text':
              '${state.hosts.length} hosts · $targets objetivos · '
              'página ${state.hostsPage + 1} de ${last + 1}',
        },
      ),
      UiNode(
        type: 'actions',
        children: [
          _button('bettercap.hosts.all', 'Todos'),
          _button('bettercap.hosts.none', 'Ninguno'),
        ],
      ),
      if (state.hosts.isEmpty)
        const UiNode(
          id: 'bettercap.hosts.empty',
          type: 'text',
          props: {'text': 'Sin hosts visibles. Inicia el motor y descubre.'},
        )
      else
        UiNode(
          id: 'bettercap.hosts',
          type: 'list',
          props: {
            'items': [for (final host in page) _hostItem(state, host)],
          },
        ),
      UiNode(
        type: 'actions',
        children: [
          _button(
            'bettercap.hosts.prev',
            'Anterior',
            enabled: state.hostsPage > 0,
          ),
          _button(
            'bettercap.hosts.next',
            'Siguiente',
            enabled: state.hostsPage < last,
          ),
        ],
      ),
      UiNode(
        type: 'actions',
        children: [
          UiNode(
            id: 'bettercap.hosts.open-plan',
            type: 'button',
            props: {'label': 'Ir al plan', 'style': 'primary', 'enabled': true},
            action: const UiAction(type: 'event', event: 'bettercap.view'),
          ),
        ],
      ),
    ];
  }

  Map<String, Object?> _hostItem(BettercapUiState state, BettercapHost host) {
    return {
      'title': _hostTitle(host),
      'subtitle': _hostSubtitle(host),
      'value': host.mac,
      'selected': state.isTarget(host),
      'action': {'type': 'event', 'event': 'bettercap.host.toggle'},
    };
  }

  String _hostTitle(BettercapHost host) {
    final ip = host.actionableIpv4;
    final name = host.hostname?.trim();
    if (ip != null) {
      if (name != null && name.isNotEmpty && name != ip) {
        return _truncate('$ip · $name', _maxText);
      }
      return ip;
    }
    if (name != null && name.isNotEmpty) return _truncate(name, _maxText);
    return host.mac;
  }

  String _hostSubtitle(BettercapHost host) {
    final parts = <String>[host.mac];
    final vendor = host.vendor?.trim();
    if (vendor != null && vendor.isNotEmpty) parts.add(vendor);
    if (host.actionableIpv4 == null) parts.add('sin IPv4');
    return _truncate(parts.join(' · '), _maxText);
  }

  List<UiNode> _planBody(BettercapUiState state) {
    final editable = _canEditPlan(state);
    final planActive = _planIsActive(state);
    final targets = state.effectiveTargetHosts.length;
    final execution = state.execution;
    final runningModules = execution?.runningModules ?? const <String>[];

    return [
      UiNode(
        type: 'section',
        props: {'title': 'Objetivos'},
        children: [
          _info(
            'bettercap.plan.targets',
            'Objetivos',
            state.allTargets
                ? 'Todos los accionables ($targets)'
                : '$targets seleccionados de ${state.hosts.length}',
          ),
          _info(
            'bettercap.plan.interface',
            'Interfaz',
            state.effectiveInterface ?? '—',
            mono: true,
          ),
        ],
      ),
      UiNode(
        type: 'section',
        props: {'title': 'Plan'},
        children: [
          _intField(
            'bettercap.plan.duration',
            'Duración (min, 0 = sin límite)',
            state.draft.durationMinutes,
            enabled: editable,
          ),
          _boolField(
            'bettercap.plan.export',
            'Exportar eventos al terminar',
            state.draft.exportEvents,
            enabled: editable,
          ),
          for (final technique in BettercapTechnique.values)
            _boolField(
              'bettercap.plan.${technique.name}',
              technique.label,
              state.draft.isSelected(technique),
              enabled: editable,
            ),
        ],
      ),
      if (state.engine == null)
        const UiNode(
          id: 'bettercap.plan.engine-warning',
          type: 'alert',
          props: {
            'severity': 'warning',
            'message': 'Inicia el motor antes de validar o ejecutar un plan.',
          },
        ),
      if (state.planErrors.isNotEmpty)
        UiNode(
          id: 'bettercap.plan.errors',
          type: 'alert',
          props: {'severity': 'error', 'message': state.planErrors.join('\n')},
        ),
      UiNode(
        type: 'section',
        props: {'title': 'Ejecución'},
        children: [
          _info('bettercap.plan.phase', 'Fase', state.planPhase.label),
          _info(
            'bettercap.plan.elapsed',
            'Transcurrido',
            _formatClock(state.elapsedSeconds),
            mono: true,
          ),
          if (state.plan != null)
            _info('bettercap.plan.summary', 'Plan', _planSummary(state.plan!)),
          if (runningModules.isNotEmpty)
            _info(
              'bettercap.plan.modules',
              'Módulos',
              _truncate(runningModules.join(', '), _maxText),
            ),
        ],
      ),
      UiNode(
        type: 'actions',
        children: [
          _button(
            'bettercap.plan.validate',
            'Validar',
            enabled: !state.busy && !planActive && state.engine != null,
          ),
          _button(
            'bettercap.plan.start',
            'Iniciar plan',
            style: 'primary',
            enabled: !state.busy && !planActive && state.engine != null,
          ),
          _button(
            'bettercap.plan.stop',
            'Detener plan',
            style: 'danger',
            enabled: !state.busy && planActive,
          ),
        ],
      ),
    ];
  }

  String _planSummary(BettercapPlan plan) {
    final techniques = plan.orderedTechniques.map((item) => item.id).join(', ');
    final duration = plan.durationMinutes > 0
        ? '${plan.durationMinutes} min'
        : 'sin límite';
    return _truncate(
      '${plan.targets.length} objetivos · $duration · $techniques',
      _maxText,
    );
  }

  List<UiNode> _historyBody(BettercapUiState state) {
    return [
      UiNode(
        type: 'actions',
        children: [_button('bettercap.history.refresh', 'Actualizar')],
      ),
      UiNode(
        id: 'bettercap.runs.count',
        type: 'text',
        props: {
          'text': state.runs.isEmpty
              ? 'Sin ejecuciones registradas.'
              : '${state.runs.length} ejecuciones (máximo $_maxRuns).',
        },
      ),
      if (state.runs.isEmpty)
        const UiNode(
          id: 'bettercap.runs.empty',
          type: 'text',
          props: {'text': 'No hay ejecuciones guardadas todavía.'},
        )
      else
        UiNode(
          id: 'bettercap.runs',
          type: 'list',
          props: {
            'items': [for (final run in state.runs) _runItem(run)],
          },
        ),
    ];
  }

  Map<String, Object?> _runItem(BettercapRun run) {
    final techniques = run.orderedTechniques
        .map((item) => item.label)
        .join(', ');
    final subtitle = <String>[
      run.result.label,
      run.reason.label,
      if (techniques.isNotEmpty) _truncate(techniques, 60),
      '${run.targets.length} objetivos',
      '${run.eventTotal} eventos',
    ].join(' · ');
    return {
      'title':
          '${_shortDate(run.startedAt)} · '
          '${_truncate(run.interfaceName, 40)}',
      'subtitle': _truncate(subtitle, _maxText),
      'value': run.id,
    };
  }

  // ---------------------------------------------------------------------
  // Common nodes
  // ---------------------------------------------------------------------

  UiNode _errorAlert(BettercapUiState state) {
    final error = state.error;
    return UiNode(
      id: 'bettercap.error',
      type: 'alert',
      props: {
        'severity': 'error',
        'message': error == null ? null : _message(error),
      },
    );
  }

  UiNode _noticeAlert(BettercapUiState state) {
    final notice = state.notice;
    final warning = state.restoreWarning;
    final message = notice == warning ? null : notice;
    return UiNode(
      id: 'bettercap.notice',
      type: 'alert',
      props: {'severity': 'info', 'message': message},
    );
  }

  UiNode _restoreAlert(BettercapUiState state) {
    return UiNode(
      id: 'bettercap.restore-warning',
      type: 'alert',
      props: {'severity': 'warning', 'message': state.restoreWarning},
    );
  }

  UiNode _info(String id, String label, String value, {bool mono = false}) {
    return UiNode(
      id: id,
      type: 'info',
      props: {'label': label, 'value': value, 'mono': mono},
    );
  }

  UiNode _intField(
    String id,
    String label,
    int value, {
    required bool enabled,
  }) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'integer',
        'label': label,
        'value': value,
        'min': 0,
        'max': _maxPlanMinutes,
        'enabled': enabled,
      },
      action: const UiAction(type: 'event', event: 'bettercap.plan.change'),
    );
  }

  UiNode _boolField(
    String id,
    String label,
    bool value, {
    required bool enabled,
  }) {
    return UiNode(
      id: id,
      type: 'field',
      props: {
        'kind': 'bool',
        'label': label,
        'value': value,
        'enabled': enabled,
      },
      action: const UiAction(type: 'event', event: 'bettercap.plan.change'),
    );
  }

  UiNode _button(
    String id,
    String label, {
    String style = 'secondary',
    bool enabled = true,
  }) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': style, 'enabled': enabled},
      action: UiAction(type: 'event', event: id),
    );
  }

  UiReduceResult _invalid(BettercapUiState state) {
    return UiReduceResult(
      state: state,
      error: const InvalidOperation('invalid_event'),
    );
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  bool _canEditPlan(BettercapUiState state) {
    if (state.busy || state.discovering) return false;
    return !_planIsActive(state);
  }

  bool _planIsActive(BettercapUiState state) {
    return state.planPhase == BettercapPlanPhase.starting ||
        state.planPhase == BettercapPlanPhase.running ||
        state.planPhase == BettercapPlanPhase.stopping;
  }

  BettercapInterface? _findInterface(
    List<BettercapInterface> interfaces,
    String? name,
  ) {
    if (name == null) return null;
    for (final item in interfaces) {
      if (item.name == name) return item;
    }
    return null;
  }

  String? _pickInterface(
    List<BettercapInterface> interfaces,
    String? preferred,
  ) {
    if (preferred != null && preferred.isNotEmpty) {
      for (final item in interfaces) {
        if (item.name == preferred) return item.name;
      }
    }
    for (final item in interfaces) {
      if (item.isDefault) return item.name;
    }
    return interfaces.isEmpty ? null : interfaces.first.name;
  }

  BettercapTechnique? _techniqueForNode(String node) {
    for (final technique in BettercapTechnique.values) {
      if (node == 'bettercap.plan.${technique.name}') return technique;
    }
    return null;
  }

  int? _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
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

  String _message(AppError error) =>
      BettercapExceptionTexts.textForError(error);

  Future<ListBettercapInterfacesOutput> _safeListInterfaces() async {
    try {
      return await _engineService.listInterfaces(
        const ListBettercapInterfacesInput(),
      );
    } catch (error) {
      return ListBettercapInterfacesFailed(UnexpectedError('$error'));
    }
  }

  Future<LoadBettercapDraftOutput> _safeLoadDraft() async {
    try {
      return await _planService.loadDraft(const LoadBettercapDraftInput());
    } catch (error) {
      return LoadBettercapDraftFailed(UnexpectedError('$error'));
    }
  }

  Future<ListBettercapRunsOutput> _safeListRuns() async {
    try {
      return await _historyService.listRuns(
        const ListBettercapRunsInput(limit: _maxRuns),
      );
    } catch (error) {
      return ListBettercapRunsFailed(UnexpectedError('$error'));
    }
  }
}

String _formatClock(int totalSeconds) {
  final seconds = totalSeconds < 0 ? 0 : totalSeconds;
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final rest = seconds % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:${two(rest)}'
      : '${two(minutes)}:${two(rest)}';
}

String _shortDate(DateTime value) {
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month $hour:$minute';
}

String _truncate(String value, int max) {
  final normalized = value.trim();
  if (normalized.length <= max) return normalized;
  return '${normalized.substring(0, max - 1)}…';
}
