import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/bettercap_panel.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/entities/nmap_assist_suggestion.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';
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
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-header-next')),
        findsOneWidget,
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
        find.byKey(const ValueKey<String>('bettercap-navigation-dial')),
        findsOneWidget,
      );
      final attackButton = tester.widget<DdIconButton>(
        find.byKey(const ValueKey<String>('bettercap-header-next')),
      );
      expect(attackButton.icon, Icons.chevron_right);
      expect(attackButton.onPressed, isNull);

      final selectAll = tester.widget<DdIconButton>(
        find.byKey(const ValueKey<String>('bettercap-select-all-targets')),
      );
      final clear = tester.widget<DdIconButton>(
        find.byKey(const ValueKey<String>('bettercap-clear-targets')),
      );
      expect(selectAll.icon, Icons.select_all);
      expect(selectAll.onPressed, isNull);
      expect(clear.icon, Icons.delete_outline);
      expect(clear.onPressed, isNull);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-app-menu')),
      );
      await tester.pump();
      expect(menus, 1);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-navigation-dial')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Apagar'), findsOneWidget);
      await tester.tap(find.text('Apagar'));
      await tester.pump();
      expect(powers, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la cabecera ordena < título > y las acciones', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host]);
      await _pumpPanel(
        tester,
        harness.cubit,
        onTogglePanel: () {},
        onPowerOff: () {},
      );

      final menu = find.byKey(const ValueKey<String>('bettercap-app-menu'));
      final title = find.text('Bettercap');
      final prev = find.byKey(const ValueKey<String>('bettercap-header-prev'));
      final next = find.byKey(const ValueKey<String>('bettercap-header-next'));
      final selectAll = find.byKey(
        const ValueKey<String>('bettercap-select-all-targets'),
      );
      final clear = find.byKey(
        const ValueKey<String>('bettercap-clear-targets'),
      );
      final engine = find.byKey(_engineToggleKey);
      final dial = find.byKey(
        const ValueKey<String>('bettercap-navigation-dial'),
      );

      for (final finder in [
        menu,
        title,
        prev,
        next,
        selectAll,
        clear,
        engine,
        dial,
      ]) {
        expect(finder, findsOneWidget);
      }
      final positions = [
        tester.getCenter(menu).dx,
        tester.getCenter(prev).dx,
        tester.getCenter(title).dx,
        tester.getCenter(next).dx,
        tester.getCenter(selectAll).dx,
        tester.getCenter(clear).dx,
        tester.getCenter(engine).dx,
        tester.getCenter(dial).dx,
      ];
      for (var index = 1; index < positions.length; index++) {
        expect(positions[index - 1], lessThan(positions[index]));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('marca todos y borra objetivos desde la cabecera', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host, _host2]);
      await _pumpPanel(tester, harness.cubit);

      final selectAll = find.byKey(
        const ValueKey<String>('bettercap-select-all-targets'),
      );
      final clear = find.byKey(
        const ValueKey<String>('bettercap-clear-targets'),
      );
      expect(tester.widget<DdIconButton>(selectAll).onPressed, isNull);
      expect(tester.widget<DdIconButton>(clear).onPressed, isNotNull);

      await tester.tap(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:20'),
        ),
      );
      await tester.pump();
      expect(harness.cubit.state.allTargets, isFalse);
      expect(tester.widget<DdIconButton>(selectAll).onPressed, isNotNull);

      await tester.tap(selectAll);
      await tester.pump();
      expect(harness.cubit.state.allTargets, isTrue);
      expect(find.byIcon(Icons.check_box), findsNWidgets(2));

      await tester.tap(clear);
      await tester.pump();
      expect(harness.cubit.state.allTargets, isFalse);
      expect(harness.cubit.state.targetMacs, isEmpty);
      expect(harness.cubit.state.effectiveTargetCount, 0);
      expect(find.byIcon(Icons.check_box), findsNothing);
      expect(tester.widget<DdIconButton>(clear).onPressed, isNull);

      await tester.tap(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:20'),
        ),
      );
      await tester.pump();
      expect(harness.cubit.state.targetMacs, {_host.mac});
      expect(find.byIcon(Icons.check_box), findsOneWidget);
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

    testWidgets('excluye un host desde el panel y lo refleja', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host, _host2]);
      await _pumpPanel(tester, harness.cubit);

      expect(harness.cubit.state.allTargets, isTrue);
      expect(find.byIcon(Icons.check_box), findsNWidgets(2));

      await tester.tap(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:20'),
        ),
      );
      await tester.pump();

      expect(harness.cubit.state.allTargets, isFalse);
      expect(harness.cubit.state.targetMacs, {_host2.mac});
      expect(harness.cubit.state.targetCount, 1);
      expect(find.byIcon(Icons.check_box), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('abre la pantalla de ataques y vuelve a hosts', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [_host]);
      await _pumpPanel(tester, harness.cubit);

      expect(
        find.byKey(const ValueKey<String>('bettercap-view-attack')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-header-next')),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-view-attack')),
        findsOneWidget,
      );
      expect(find.byKey(_hostsKey), findsNothing);
      expect(find.text('Todos los objetivos (1)'), findsOneWidget);
      expect(
        tester
            .widget<DdIconButton>(
              find.byKey(const ValueKey<String>('bettercap-header-next')),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-select-all-targets')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-clear-targets')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-header-prev')),
      );
      await tester.pump();

      expect(find.byKey(_hostsKey), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-view-attack')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-select-all-targets')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-clear-targets')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('inicia el ataque con el chevron > de la cabecera', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      final plan = buildBettercapPlan().copyWith(
        techniques: {BettercapTechnique.arpSpoof},
      );
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(plan);
      harness.plan.startOutput = StartBettercapPlanSuccess(
        BettercapExecution(plan: plan, startedAt: DateTime(2026, 10, 31, 12)),
      );
      await harness.startWithHosts(const [_host, _host2]);
      await _pumpPanel(tester, harness.cubit);

      final next = find.byKey(const ValueKey<String>('bettercap-header-next'));
      await tester.tap(next);
      await tester.pump();
      expect(tester.widget<DdIconButton>(next).onPressed, isNull);

      await tester.tap(
        find.byKey(
          ValueKey<String>(
            'bettercap-technique-${BettercapTechnique.arpSpoof.id}',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(tester.widget<DdIconButton>(next).onPressed, isNotNull);

      await tester.tap(next);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('bettercap-view-options')),
        findsOneWidget,
      );
      expect(tester.widget<DdIconButton>(next).onPressed, isNotNull);

      await tester.tap(next);
      await tester.pump();
      await tester.pump();

      expect(harness.plan.startCalls, 1);
      expect(
        find.byKey(const ValueKey<String>('bettercap-view-running')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<DdText>(
              find.byKey(const ValueKey<String>('bettercap-header-status')),
            )
            .text,
        startsWith('En ejecución'),
      );
      expect(tester.widget<DdIconButton>(next).onPressed, isNull);
      expect(
        find.byKey(const ValueKey<String>('bettercap-start-attack')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-attack-status')),
        findsNothing,
      );
      final stop = find.byKey(const ValueKey<String>('bettercap-running-stop'));
      expect(stop, findsOneWidget);
      expect(tester.widget<DdIconButton>(stop).onPressed, isNotNull);

      await tester.tap(stop);
      await tester.pump();
      await tester.pump();

      expect(harness.plan.stopCalls, 1);
      expect(
        tester
            .widget<DdText>(
              find.byKey(const ValueKey<String>('bettercap-header-status')),
            )
            .text,
        startsWith('Finalizado'),
      );
      expect(stop, findsNothing);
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
