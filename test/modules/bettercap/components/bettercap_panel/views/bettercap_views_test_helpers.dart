import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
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

import '../cubit/bettercap_cubit_test_fakes.dart';

/// Motor falso con futures controlables para probar estados transitorios.
///
/// Expone [eventsController] para inyectar eventos en el cubit igual que lo
/// haría el WebSocket real, sin abrir red ni procesos.
final class FakeViewEngine implements IBettercapEngineService {
  FakeViewEngine() {
    startOutput = StartBettercapEngineSuccess(
      buildBettercapEngine(events: eventsController.stream),
    );
  }

  final StreamController<BettercapEvent> eventsController =
      StreamController<BettercapEvent>.broadcast();

  late StartBettercapEngineOutput startOutput;
  StopBettercapEngineOutput stopOutput = const StopBettercapEngineSuccess(
    BettercapStopReport(),
  );
  ListBettercapInterfacesOutput interfacesOutput =
      const ListBettercapInterfacesSuccess(<BettercapInterface>[]);
  ReadBettercapModulesOutput modulesOutput = const ReadBettercapModulesSuccess(
    <BettercapModuleState>[],
  );
  RefreshBettercapHostsOutput refreshOutput =
      const RefreshBettercapHostsSuccess(<BettercapHost>[]);
  DiscoverBettercapHostsOutput discoverOutput =
      const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport());

  Completer<RefreshBettercapHostsOutput>? refreshCompleter;
  Completer<DiscoverBettercapHostsOutput>? discoverCompleter;
  Completer<StopBettercapEngineOutput>? stopCompleter;

  int refreshCalls = 0;
  int discoverCalls = 0;
  int cancelCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;

  @override
  Stream<BettercapEvent> get events => const Stream<BettercapEvent>.empty();

  @override
  Future<ListBettercapInterfacesOutput> listInterfaces(
    ListBettercapInterfacesInput input,
  ) async {
    return interfacesOutput;
  }

  @override
  Future<StartBettercapEngineOutput> startEngine(
    StartBettercapEngineInput input,
  ) async {
    startCalls++;
    return startOutput;
  }

  @override
  Future<StopBettercapEngineOutput> stopEngine(
    StopBettercapEngineInput input,
  ) async {
    stopCalls++;
    final completer = stopCompleter;
    if (completer != null) return completer.future;
    return stopOutput;
  }

  @override
  Future<RefreshBettercapHostsOutput> refreshHosts(
    RefreshBettercapHostsInput input,
  ) async {
    refreshCalls++;
    final completer = refreshCompleter;
    if (completer != null) return completer.future;
    return refreshOutput;
  }

  @override
  Future<DiscoverBettercapHostsOutput> discoverHosts(
    DiscoverBettercapHostsInput input,
  ) async {
    discoverCalls++;
    final completer = discoverCompleter;
    if (completer != null) return completer.future;
    return discoverOutput;
  }

  @override
  Future<CancelBettercapDiscoveryOutput> cancelDiscovery(
    CancelBettercapDiscoveryInput input,
  ) async {
    cancelCalls++;
    return const CancelBettercapDiscoverySuccess();
  }

  @override
  Future<ReadBettercapModulesOutput> readModules(
    ReadBettercapModulesInput input,
  ) async {
    return modulesOutput;
  }
}

/// Arnés compartido por los widget tests de las vistas de hosts.
final class BettercapViewHarness {
  BettercapViewHarness() {
    cubit = BettercapCubit(
      engineService: engine,
      planService: plan,
      historyService: history,
    );
  }

  final FakeViewEngine engine = FakeViewEngine();
  final FakeBettercapPlanService plan = FakeBettercapPlanService();
  final FakeBettercapHistoryService history = FakeBettercapHistoryService();
  late final BettercapCubit cubit;

  /// Arranca el motor y publica [hosts] como respuesta del refresco inicial.
  Future<void> startWithHosts(List<BettercapHost> hosts) async {
    engine.interfacesOutput = const ListBettercapInterfacesSuccess([
      BettercapInterface(
        name: 'wlan0',
        ipv4: '10.0.0.10',
        prefixLength: 24,
        mac: '00:11:22:33:44:55',
        isDefault: true,
      ),
    ]);
    engine.refreshOutput = RefreshBettercapHostsSuccess(hosts);
    await cubit.initialize();
    await cubit.startEngine();
  }

  /// Arranca el motor con un stream de eventos controlable.
  Future<void> startWithEvents(List<BettercapEvent> events) async {
    await startWithHosts(const []);
    publishEvents(events);
  }

  /// Inyecta eventos en el stream que escucha el cubit.
  ///
  /// Los tests deben hacer `pump` después para dejar correr el batch.
  void publishEvents(Iterable<BettercapEvent> events) {
    for (final event in events) {
      engine.eventsController.add(event);
    }
  }

  Future<void> dispose() async {
    await cubit.close();
    await engine.eventsController.close();
  }
}

/// Fija la ventana de test al tamaño de la LCD SPI de 3.5".
void setLcdViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(480, 320);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Envuelve una vista con el tema real y el tamaño de la LCD.
Widget wrapView(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(DdSpacing.sm), child: child),
    ),
  );
}
