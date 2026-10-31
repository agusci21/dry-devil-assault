import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/bettercap_panel.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/nmap_assist_suggestion.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_output.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';

import 'cubit/bettercap_cubit_test_fakes.dart';
import 'views/bettercap_views_test_helpers.dart';

const _interface = BettercapInterface(
  name: 'eth0',
  ipv4: '192.168.1.10',
  prefixLength: 24,
  mac: '00:11:22:33:44:55',
  isDefault: true,
);

const _host = BettercapHost(
  mac: 'aa:bb:cc:dd:ee:20',
  ipv4: '192.168.1.20',
  hostname: 'host-20',
  vendor: 'Synology',
);

const _host2 = BettercapHost(
  mac: 'aa:bb:cc:dd:ee:21',
  ipv4: '192.168.1.21',
  hostname: 'host-21',
);

const _engineToggleKey = ValueKey<String>('bettercap-engine-toggle');
const _panelKey = ValueKey<String>('bettercap-panel');
const _hostsKey = ValueKey<String>('bettercap-view-hosts');

/// Arnés del panel con servicios falsos y timers deterministas.
final class _PanelHarness {
  _PanelHarness({
    FakeBettercapSettingsService? settings,
    FakeBettercapNmapAssistService? assist,
    Duration nmapAssistInterval = BettercapConstants.nmapAssistInterval,
  }) {
    engine.startOutput = StartBettercapEngineSuccess(
      buildBettercapEngine(events: engine.eventsController.stream),
    );
    cubit = BettercapCubit(
      engineService: engine,
      planService: plan,
      historyService: history,
      settingsService: settings,
      nmapAssistService: assist,
      timerFactory: timers.call,
      nmapAssistInterval: nmapAssistInterval,
    );
  }

  final FakeBettercapEngineService engine = FakeBettercapEngineService();
  final FakeBettercapPlanService plan = FakeBettercapPlanService();
  final FakeBettercapHistoryService history = FakeBettercapHistoryService();
  final FakeBettercapTimers timers = FakeBettercapTimers();
  late final BettercapCubit cubit;

  Future<void> startWithHosts(List<BettercapHost> hosts) async {
    engine.listInterfacesOutput = const ListBettercapInterfacesSuccess([
      _interface,
    ]);
    engine.refreshOutput = RefreshBettercapHostsSuccess(hosts);
    await cubit.initialize();
    await cubit.startEngine();
  }

  Future<void> dispose() async {
    if (!cubit.isClosed) await cubit.close();
    await engine.eventsController.close();
  }
}

_PanelHarness _harness({
  FakeBettercapSettingsService? settings,
  FakeBettercapNmapAssistService? assist,
  Duration nmapAssistInterval = BettercapConstants.nmapAssistInterval,
}) {
  final harness = _PanelHarness(
    settings: settings,
    assist: assist,
    nmapAssistInterval: nmapAssistInterval,
  );
  addTearDown(harness.dispose);
  return harness;
}

Widget _wrap(BettercapPanel panel) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(body: panel),
  );
}

Future<void> _pumpPanel(
  WidgetTester tester,
  BettercapCubit cubit, {
  bool ownsCubit = false,
  VoidCallback? onTogglePanel,
  VoidCallback? onPowerOff,
}) async {
  await tester.pumpWidget(
    _wrap(
      BettercapPanel(
        cubit: cubit,
        ownsCubit: ownsCubit,
        onTogglePanel: onTogglePanel,
        onPowerOff: onPowerOff,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('BettercapPanel', () {
    testWidgets('renderiza cabecera y hosts sin MAC ni detalle', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host]);
      await _pumpPanel(tester, harness.cubit);

      expect(find.byKey(_panelKey), findsOneWidget);
      expect(find.text('Bettercap'), findsOneWidget);
      expect(find.text('Hosts (1) · Listo'), findsOneWidget);
      expect(find.byKey(_hostsKey), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:20'),
        ),
        findsOneWidget,
      );
      expect(find.text('host-20'), findsOneWidget);
      expect(find.text('192.168.1.20'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:20'), findsNothing);
      expect(find.byIcon(Icons.info_outline), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('bettercap-header-menu')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-header-metrics')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-header-prev')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-header-next')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-stop-all')),
        findsNothing,
      );
      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-detail-aa:bb:cc:dd:ee:20'),
        ),
        findsNothing,
      );
      expect(find.byKey(_hostsKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mantiene el menú de navegación y el apagado en la cabecera', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      var menus = 0;
      var powers = 0;
      await _pumpPanel(
        tester,
        harness.cubit,
        onTogglePanel: () => menus++,
        onPowerOff: () => powers++,
      );

      expect(
        find.byKey(const ValueKey<String>('bettercap-app-menu')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-power-off')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-app-menu')),
      );
      await tester.pump();
      expect(menus, 1);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-power-off')),
      );
      await tester.pump();
      expect(powers, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('inicia y detiene el motor desde la cabecera', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_interface]);
      await harness.cubit.initialize();
      await _pumpPanel(tester, harness.cubit);

      final start = tester.widget<DdIconButton>(find.byKey(_engineToggleKey));
      expect(start.icon, Icons.play_arrow);
      expect(start.danger, isFalse);

      await tester.tap(find.byKey(_engineToggleKey));
      await tester.pump();
      await tester.pump();
      expect(harness.engine.startCalls, 1);
      final stop = tester.widget<DdIconButton>(find.byKey(_engineToggleKey));
      expect(stop.icon, Icons.stop_circle_outlined);
      expect(stop.danger, isTrue);

      await tester.tap(find.byKey(_engineToggleKey));
      await tester.pump();
      await tester.pump();
      expect(harness.engine.stopCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el descubrimiento automático refresca la lista', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host]);
      await _pumpPanel(tester, harness.cubit);
      harness.engine.refreshOutput = const RefreshBettercapHostsSuccess([
        _host,
        _host2,
      ]);

      harness.engine.completeDiscovery(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:21'),
        ),
        findsOneWidget,
      );
      expect(harness.engine.discoverCalls, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el motor arranca con descubrimiento y lo cancela al parar', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_interface]);
      await harness.cubit.initialize();
      await _pumpPanel(tester, harness.cubit);

      expect(harness.engine.discoverCalls, 0);
      expect(
        find.byKey(const ValueKey<String>('bettercap-discover')),
        findsNothing,
      );

      await tester.tap(find.byKey(_engineToggleKey));
      await tester.pump();
      await tester.pump();

      expect(harness.engine.startCalls, 1);
      expect(harness.engine.discoverCalls, 1);
      expect(harness.engine.pendingDiscoveries, 1);

      await tester.tap(find.byKey(_engineToggleKey));
      await tester.pump();
      await tester.pump();

      expect(harness.engine.stopCalls, 1);
      expect(harness.engine.cancelCalls, 1);
      expect(harness.engine.discoverCalls, 1);
      expect(harness.engine.pendingDiscoveries, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('selecciona un host desde el panel y lo refleja el contador', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host]);
      await _pumpPanel(tester, harness.cubit);

      expect(find.text('0 de 16 seleccionados'), findsOneWidget);

      await tester.tap(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:20'),
        ),
      );
      await tester.pump();

      expect(harness.cubit.state.targetMacs, contains(_host.mac));
      expect(harness.cubit.state.targetCount, 1);
      expect(find.text('1 de 16 seleccionados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra el error de refresco y reintenta', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      harness.engine.refreshOutput = const RefreshBettercapHostsFailed(
        CouldNotExecute('bettercap_api_connection'),
      );
      await harness.cubit.refreshHosts(force: true);
      await _pumpPanel(tester, harness.cubit);

      expect(find.text('Sin conexión con el motor'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);

      harness.engine.refreshOutput = const RefreshBettercapHostsSuccess([
        _host,
      ]);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:20'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra el error de arranque del motor', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_interface]);
      harness.engine.startOutput = const StartBettercapEngineFailed(
        CouldNotExecute('bettercap_start'),
      );
      await harness.cubit.initialize();
      await _pumpPanel(tester, harness.cubit);

      await tester.tap(find.byKey(_engineToggleKey));
      await tester.pumpAndSettle();

      expect(find.text('Bettercap no pudo iniciarse'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ownsCubit=true cierra el cubit al desmontarse', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await _pumpPanel(tester, harness.cubit, ownsCubit: true);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      expect(harness.cubit.isClosed, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('al volver a montar recarga el nivel de operador', (
      tester,
    ) async {
      setLcdViewport(tester);
      const suggestion = NmapAssistSuggestion(
        mac: 'aa:bb:cc:dd:ee:50',
        ipv4: '192.168.1.50',
        hostname: 'camara',
      );
      final settings = FakeBettercapSettingsService();
      final assist = FakeBettercapNmapAssistService()
        ..output = const RunNmapAssistSuccess([suggestion]);
      final harness = _harness(settings: settings, assist: assist);

      await harness.startWithHosts(const []);
      await _pumpPanel(tester, harness.cubit);

      final nmapRow = find.byKey(
        const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:50'),
      );
      expect(nmapRow, findsOneWidget);
      expect(assist.runCalls, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      settings.settings = const AppSettings(
        bettercapNmapAssistLevel: NmapAssistLevel.off,
      );
      await _pumpPanel(tester, harness.cubit);
      await tester.pumpAndSettle();

      expect(nmapRow, findsNothing);
      expect(assist.cancelCalls, 1);
      expect(assist.runCalls, 1);
      expect(harness.cubit.state.hosts, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
