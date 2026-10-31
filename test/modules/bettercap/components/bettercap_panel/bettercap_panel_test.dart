import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/bettercap_panel.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';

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
  _PanelHarness() {
    engine.startOutput = StartBettercapEngineSuccess(
      buildBettercapEngine(events: engine.eventsController.stream),
    );
    cubit = BettercapCubit(
      engineService: engine,
      planService: plan,
      historyService: history,
      timerFactory: timers.call,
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

_PanelHarness _harness() {
  final harness = _PanelHarness();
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
    testWidgets('renderiza cabecera, hosts y detalle', (tester) async {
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

      await tester.tap(
        find.byKey(
          const ValueKey<String>('bettercap-host-detail-aa:bb:cc:dd:ee:20'),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-detail-aa:bb:cc:dd:ee:20'),
        ),
        findsOneWidget,
      );
      expect(find.text('Synology'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-host-detail-back')),
      );
      await tester.pump();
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
      await tester.pumpAndSettle();
      expect(harness.engine.startCalls, 1);
      final stop = tester.widget<DdIconButton>(find.byKey(_engineToggleKey));
      expect(stop.icon, Icons.stop_circle_outlined);
      expect(stop.danger, isTrue);

      await tester.tap(find.byKey(_engineToggleKey));
      await tester.pumpAndSettle();
      expect(harness.engine.stopCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('actualizar refresca la lista', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host]);
      await _pumpPanel(tester, harness.cubit);
      harness.engine.refreshOutput = const RefreshBettercapHostsSuccess([
        _host,
        _host2,
      ]);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-hosts-refresh')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:21'),
        ),
        findsOneWidget,
      );
      expect(harness.engine.refreshCalls, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('descubrir muestra Cancelar y permite cancelar', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      harness.engine.discoverCompleter =
          Completer<DiscoverBettercapHostsOutput>();
      await _pumpPanel(tester, harness.cubit);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-discover')),
      );
      await tester.pump();
      expect(harness.engine.discoverCalls, 1);
      expect(find.text('Cancelar'), findsOneWidget);
      expect(harness.cubit.state.hostsLoading, isTrue);

      await tester.tap(find.text('Cancelar'));
      await tester.pump();
      expect(harness.engine.cancelCalls, 1);

      harness.engine.discoverCompleter!.complete(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
      );
      await tester.pumpAndSettle();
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
  });
}
