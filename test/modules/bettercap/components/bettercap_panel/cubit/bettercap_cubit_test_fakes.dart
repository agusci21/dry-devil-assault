import 'dart:async';
import 'dart:collection';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/bettercap/i_port_probe.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/i_bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/cancel_discovery/cancel_discovery_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/cancel_discovery/cancel_discovery_output.dart';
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
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_output.dart';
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
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_output.dart';

/// Motor falso con streams controlables y contadores de llamadas.
final class FakeBettercapEngineService implements IBettercapEngineService {
  ListBettercapInterfacesOutput listInterfacesOutput =
      const ListBettercapInterfacesSuccess(<BettercapInterface>[]);
  StartBettercapEngineOutput startOutput = const StartBettercapEngineFailed(
    GenericError(),
  );
  StopBettercapEngineOutput stopOutput = const StopBettercapEngineSuccess(
    BettercapStopReport(),
  );
  RefreshBettercapHostsOutput refreshOutput =
      const RefreshBettercapHostsSuccess(<BettercapHost>[]);
  ReadBettercapModulesOutput modulesOutput = const ReadBettercapModulesSuccess(
    <BettercapModuleState>[],
  );

  final StreamController<BettercapEvent> eventsController =
      StreamController<BettercapEvent>.broadcast();

  /// Descubrimientos en vuelo, en orden de llegada.
  final Queue<Completer<DiscoverBettercapHostsOutput>> _pendingDiscoveries =
      Queue<Completer<DiscoverBettercapHostsOutput>>();

  int listInterfacesCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;
  int refreshCalls = 0;
  int discoverCalls = 0;
  int cancelCalls = 0;
  int modulesCalls = 0;

  StartBettercapEngineInput? lastStart;
  StopBettercapEngineInput? lastStop;
  RefreshBettercapHostsInput? lastRefresh;
  DiscoverBettercapHostsInput? lastDiscover;

  @override
  Stream<BettercapEvent> get events => eventsController.stream;

  /// Descubrimientos que siguen esperando a que el test los complete.
  int get pendingDiscoveries => _pendingDiscoveries.length;

  /// Completa el descubrimiento más antiguo pendiente.
  void completeDiscovery(DiscoverBettercapHostsOutput output) {
    if (_pendingDiscoveries.isEmpty) {
      throw StateError('No hay descubrimientos pendientes');
    }
    _pendingDiscoveries.removeFirst().complete(output);
  }

  /// Completa el descubrimiento más reciente pendiente.
  void completeLatestDiscovery(DiscoverBettercapHostsOutput output) {
    if (_pendingDiscoveries.isEmpty) {
      throw StateError('No hay descubrimientos pendientes');
    }
    _pendingDiscoveries.removeLast().complete(output);
  }

  @override
  Future<ListBettercapInterfacesOutput> listInterfaces(
    ListBettercapInterfacesInput input,
  ) async {
    listInterfacesCalls++;
    return listInterfacesOutput;
  }

  @override
  Future<StartBettercapEngineOutput> startEngine(
    StartBettercapEngineInput input,
  ) async {
    startCalls++;
    lastStart = input;
    return startOutput;
  }

  @override
  Future<StopBettercapEngineOutput> stopEngine(
    StopBettercapEngineInput input,
  ) async {
    stopCalls++;
    lastStop = input;
    return stopOutput;
  }

  @override
  Future<RefreshBettercapHostsOutput> refreshHosts(
    RefreshBettercapHostsInput input,
  ) async {
    refreshCalls++;
    lastRefresh = input;
    return refreshOutput;
  }

  @override
  Future<DiscoverBettercapHostsOutput> discoverHosts(
    DiscoverBettercapHostsInput input,
  ) {
    discoverCalls++;
    lastDiscover = input;
    final completer = Completer<DiscoverBettercapHostsOutput>();
    _pendingDiscoveries.add(completer);
    return completer.future;
  }

  @override
  Future<CancelBettercapDiscoveryOutput> cancelDiscovery(
    CancelBettercapDiscoveryInput input,
  ) async {
    cancelCalls++;
    if (_pendingDiscoveries.isNotEmpty) {
      _pendingDiscoveries.removeFirst().complete(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
      );
    }
    return const CancelBettercapDiscoverySuccess();
  }

  @override
  Future<ReadBettercapModulesOutput> readModules(
    ReadBettercapModulesInput input,
  ) async {
    modulesCalls++;
    return modulesOutput;
  }
}

/// Servicio de plan falso con salidas y contadores.
final class FakeBettercapPlanService implements IBettercapPlanService {
  ValidateBettercapPlanOutput validateOutput =
      const ValidateBettercapPlanFailed(InvalidOperation('targets_empty'));
  StartBettercapPlanOutput startOutput = const StartBettercapPlanFailed(
    GenericError(),
  );
  StopBettercapPlanOutput stopOutput = const StopBettercapPlanSuccess(
    BettercapStopReport(),
  );
  LoadBettercapDraftOutput loadOutput = const LoadBettercapDraftSuccess(
    BettercapPlanDraft(),
  );
  SaveBettercapDraftOutput saveOutput = const SaveBettercapDraftSuccess();

  int validateCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;
  int loadCalls = 0;
  int saveCalls = 0;

  ValidateBettercapPlanInput? lastValidate;
  StartBettercapPlanInput? lastStart;
  StopBettercapPlanInput? lastStop;
  SaveBettercapDraftInput? lastSave;

  @override
  Future<ValidateBettercapPlanOutput> validatePlan(
    ValidateBettercapPlanInput input,
  ) async {
    validateCalls++;
    lastValidate = input;
    return validateOutput;
  }

  @override
  Future<StartBettercapPlanOutput> startPlan(
    StartBettercapPlanInput input,
  ) async {
    startCalls++;
    lastStart = input;
    return startOutput;
  }

  @override
  Future<StopBettercapPlanOutput> stopPlan(StopBettercapPlanInput input) async {
    stopCalls++;
    lastStop = input;
    return stopOutput;
  }

  @override
  Future<LoadBettercapDraftOutput> loadDraft(
    LoadBettercapDraftInput input,
  ) async {
    loadCalls++;
    return loadOutput;
  }

  @override
  Future<SaveBettercapDraftOutput> saveDraft(
    SaveBettercapDraftInput input,
  ) async {
    saveCalls++;
    lastSave = input;
    return saveOutput;
  }
}

/// Servicio de historial falso con salidas y contadores.
final class FakeBettercapHistoryService implements IBettercapHistoryService {
  ListBettercapRunsOutput listOutput = const ListBettercapRunsSuccess(
    <BettercapRun>[],
  );
  SaveBettercapRunOutput saveOutput = const SaveBettercapRunSuccess();

  int listCalls = 0;
  int saveCalls = 0;

  @override
  Future<ListBettercapRunsOutput> listRuns(ListBettercapRunsInput input) async {
    listCalls++;
    return listOutput;
  }

  @override
  Future<SaveBettercapRunOutput> saveRun(SaveBettercapRunInput input) async {
    saveCalls++;
    return saveOutput;
  }
}

/// Sonda de puertos falsa, sin abrir sockets.
final class FakePortProbe implements IPortProbe {
  Set<int> busy = const {};
  int calls = 0;
  List<int>? lastPorts;

  @override
  Future<bool> isBusy(int port) async => busy.contains(port);

  @override
  Future<Set<int>> busyPorts(Iterable<int> ports) async {
    calls++;
    final requested = ports.toList(growable: false);
    lastPorts = requested;
    return busy.intersection(requested.toSet());
  }
}

/// Servicio de ajustes falso: devuelve [settings] salvo [loadOutput] forzado.
final class FakeBettercapSettingsService implements ISettingsService {
  FakeBettercapSettingsService({this.settings = AppSettings.defaults});

  AppSettings settings;
  LoadSettingsOutput? loadOutput;
  int loadCalls = 0;
  int saveCalls = 0;

  @override
  Future<LoadSettingsOutput> load(LoadSettingsInput input) async {
    loadCalls++;
    return loadOutput ?? LoadSettingsSuccess(settings);
  }

  @override
  Future<SaveSettingsOutput> save(SaveSettingsInput input) async {
    saveCalls++;
    settings = input.settings;
    return SaveSettingsSuccess(settings: input.settings, persisted: true);
  }

  @override
  Future<ListDirectoriesOutput> listDirectories(
    ListDirectoriesInput input,
  ) async {
    return ListDirectoriesSuccess(
      path: input.path.isEmpty ? '/' : input.path,
      directories: const [],
    );
  }

  @override
  Future<CheckWritableOutput> checkWritable(CheckWritableInput input) async {
    return const CheckWritableSuccess(true);
  }

  @override
  String parentOf(String path) => '/';
}

/// Servicio de ayuda Nmap falso con contadores y resultado controlable.
final class FakeBettercapNmapAssistService
    implements IBettercapNmapAssistService {
  RunNmapAssistOutput output = const RunNmapAssistSuccess([]);
  Completer<RunNmapAssistOutput>? completer;
  int runCalls = 0;
  int cancelCalls = 0;
  RunNmapAssistInput? lastInput;

  @override
  Future<RunNmapAssistOutput> run(RunNmapAssistInput input) {
    runCalls++;
    lastInput = input;
    final pending = completer;
    if (pending != null) return pending.future;
    return Future.value(output);
  }

  @override
  void cancel() => cancelCalls++;
}

/// Temporizador falso que los tests disparan manualmente.
final class FakeBettercapTimer implements Timer {
  FakeBettercapTimer(this.duration, this.callback);

  final Duration duration;
  final void Function() callback;
  bool _active = true;
  int _tick = 0;

  @override
  bool get isActive => _active;

  @override
  int get tick => _tick;

  @override
  void cancel() => _active = false;

  /// Dispara el callback una vez si sigue activo.
  void fire() {
    if (!_active) return;
    _tick++;
    callback();
  }
}

/// Colección de timers falsos creados por la fábrica inyectada.
final class FakeBettercapTimers {
  final List<FakeBettercapTimer> created = [];

  Timer call(Duration interval, void Function() onTick) {
    final timer = FakeBettercapTimer(interval, onTick);
    created.add(timer);
    return timer;
  }

  /// Último timer creado con [interval], o `null`.
  FakeBettercapTimer? lastFor(Duration interval) {
    for (var index = created.length - 1; index >= 0; index--) {
      if (created[index].duration == interval) return created[index];
    }
    return null;
  }

  /// Dispara el último timer creado con [interval].
  bool fireFor(Duration interval) {
    final timer = lastFor(interval);
    if (timer == null) return false;
    timer.fire();
    return true;
  }
}

/// Construye un motor con streams controlables.
BettercapEngine buildBettercapEngine({
  String sessionId = 'session-1',
  String interfaceName = 'eth0',
  String ipv4 = '192.168.1.10',
  String prefix = '24',
  String? gatewayIpv4 = '192.168.1.1',
  bool passiveRecon = false,
  Stream<BettercapEvent>? events,
  Stream<BettercapEngineNotice>? notices,
}) {
  return BettercapEngine(
    sessionId: sessionId,
    interfaceName: interfaceName,
    ipv4: ipv4,
    prefix: prefix,
    mac: 'b8:27:eb:12:34:56',
    gatewayIpv4: gatewayIpv4,
    gatewayMac: gatewayIpv4 == null ? null : 'aa:bb:cc:00:00:01',
    version: '2.32.0',
    startedAt: DateTime(2026, 10, 30, 12),
    events: events ?? const Stream<BettercapEvent>.empty(),
    notices: notices ?? const Stream<BettercapEngineNotice>.empty(),
    passiveRecon: passiveRecon,
  );
}

/// Plan de ejemplo para las validaciones exitosas.
BettercapPlan buildBettercapPlan({int durationMinutes = 5}) {
  return BettercapPlan(
    id: '20261030-120000-abcd',
    interfaceName: 'eth0',
    targets: [
      BettercapRunTarget.fromHost(
        const BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
      ),
    ],
    techniques: const {},
    durationMinutes: durationMinutes,
    arp: const ArpSpoofOptions(),
    sniff: const NetSniffOptions(),
    dns: const DnsSpoofOptions(),
    http: ProxyOptions.httpDefaults,
    https: ProxyOptions.httpsDefaults,
    exportEvents: false,
    createdAt: DateTime(2026, 10, 30, 12),
    interfaceIpv4: '192.168.1.10',
    gatewayIpv4: '192.168.1.1',
  );
}

/// Error genérico con código estable para tests de mapeo.
AppError testError([String code = 'unexpected_error']) => GenericError();
