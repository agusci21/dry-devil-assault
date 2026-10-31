import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/session_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/run_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';

import '../cubit/bettercap_cubit_test_fakes.dart';
import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

const _interfaces = [
  BettercapInterface(
    name: 'eth0',
    ipv4: '192.168.1.10',
    prefixLength: 24,
    mac: '00:11:22:33:44:55',
    isDefault: true,
  ),
  BettercapInterface(
    name: 'wlan0',
    ipv4: '192.168.1.11',
    prefixLength: 24,
    mac: '00:11:22:33:44:66',
    isWireless: true,
  ),
];

Future<void> _initializeStopped(BettercapViewHarness harness) async {
  harness.engine.interfacesOutput = const ListBettercapInterfacesSuccess(
    _interfaces,
  );
  await harness.cubit.initialize();
}

BettercapRun _run(int index) {
  final startedAt = DateTime(2026, 10, 30, 12, index);
  return BettercapRun(
    id: 'run-$index',
    startedAt: startedAt,
    endedAt: startedAt.add(const Duration(minutes: 5)),
    interfaceName: 'eth0',
    targets: const [
      BettercapRunTarget(
        mac: 'aa:bb:cc:dd:ee:01',
        ipv4: '192.168.1.20',
        hostname: 'host-20',
      ),
    ],
    techniques: const {BettercapTechnique.arpSpoof},
    durationSeconds: 300,
    reason: BettercapStopReason.manual,
    result: BettercapRunResult.stopped,
  );
}

void main() {
  group('BettercapSessionView', () {
    testWidgets('muestra interfaz y acciones sin cartel legal ni banner', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await _initializeStopped(harness);

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-view-session')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-session-legal')),
        findsNothing,
      );
      expect(find.textContaining('auditorías autorizadas'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('bettercap-engine-status-banner')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-engine-toggle')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-interface-eth0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-interface-wlan0')),
        findsOneWidget,
      );
      final eth0 = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-interface-eth0')),
      );
      expect(eth0.selected, isTrue);

      final discover = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-discover')),
      );
      final refresh = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-session-refresh')),
      );
      expect(discover.onPressed, isNull);
      expect(refresh.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('habilita descubrir y actualizar con el motor listo', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      final discover = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-discover')),
      );
      final refresh = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-session-refresh')),
      );
      expect(discover.onPressed, isNotNull);
      expect(refresh.onPressed, isNotNull);

      final wlan0 = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-interface-wlan0')),
      );
      expect(wlan0.onPressed, isNull);

      final before = harness.engine.refreshCalls;
      final refreshKey = find.byKey(
        const ValueKey<String>('bettercap-session-refresh'),
      );
      await tester.ensureVisible(refreshKey);
      await tester.pumpAndSettle();
      await tester.tap(refreshKey);
      await tester.pumpAndSettle();

      expect(harness.engine.refreshCalls, before + 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('descubre y cancela el descubrimiento', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      harness.engine.discoverCompleter =
          Completer<DiscoverBettercapHostsOutput>();

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('bettercap-discover')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-discover')),
      );
      await tester.pump();

      expect(harness.engine.discoverCalls, 1);
      expect(find.text('Cancelar'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pump();

      expect(harness.engine.cancelCalls, 1);

      harness.engine.discoverCompleter!.complete(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Descubrir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra solo el estado del plan en Sesión', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [
        BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
      ]);

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const ValueKey<String>('bettercap-session-plan-label')),
        findsOneWidget,
      );
      expect(find.text('Plan: Sin plan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('normaliza el error de motor ausente', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await _initializeStopped(harness);
      harness.engine.startOutput = const StartBettercapEngineFailed(
        NotFound('bettercap_unavailable'),
      );
      await harness.cubit.startEngine();

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Bettercap no está instalado'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('normaliza el error de arranque del motor', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await _initializeStopped(harness);
      harness.engine.startOutput = const StartBettercapEngineFailed(
        CouldNotExecute('bettercap_start'),
      );
      await harness.cubit.startEngine();

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Bettercap no pudo iniciarse'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra el plan en ejecución y el tiempo', (tester) async {
      setLcdViewport(tester);
      final engine = FakeViewEngine();
      final plan = FakeBettercapPlanService();
      final history = FakeBettercapHistoryService();
      final timers = FakeBettercapTimers();
      final cubit = BettercapCubit(
        engineService: engine,
        planService: plan,
        historyService: history,
        timerFactory: timers.call,
      );
      addTearDown(() async {
        await cubit.close();
        await engine.eventsController.close();
      });

      engine.interfacesOutput = const ListBettercapInterfacesSuccess(
        _interfaces,
      );
      engine.refreshOutput = const RefreshBettercapHostsSuccess(
        <BettercapHost>[],
      );
      plan.validateOutput = ValidateBettercapPlanSuccess(buildBettercapPlan());
      plan.startOutput = StartBettercapPlanSuccess(
        BettercapExecution(
          plan: buildBettercapPlan(),
          startedAt: DateTime(2026, 10, 30, 12),
        ),
      );

      await cubit.initialize();
      await cubit.startEngine();
      await cubit.startPlan();

      await tester.pumpWidget(wrapView(BettercapSessionView(cubit: cubit)));
      await tester.pump();

      expect(cubit.state.planPhase, BettercapPlanPhase.running);
      expect(find.text('Plan: En ejecución · 5 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no duplica la navegación del menú lateral', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await _initializeStopped(harness);

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      for (final key in [
        'bettercap-open-host-v',
        'bettercap-open-events-v',
        'bettercap-open-plan-v',
      ]) {
        expect(find.byKey(ValueKey<String>(key)), findsNothing);
      }
      expect(find.text('Ver hosts'), findsNothing);
      expect(find.text('Ver eventos'), findsNothing);
      expect(find.text('Abrir plan'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('despliega las últimas cinco ejecuciones y abre historial', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.history.listOutput = ListBettercapRunsSuccess([
        for (var index = 0; index < 7; index++) _run(index),
      ]);
      await _initializeStopped(harness);
      var opened = 0;

      await tester.pumpWidget(
        wrapView(
          BettercapSessionView(
            cubit: harness.cubit,
            onOpenHistory: () => opened++,
          ),
        ),
      );
      await tester.pump();

      final toggle = find.byKey(
        const ValueKey<String>('bettercap-history-toggle'),
      );
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pump();

      final cards = tester.widgetList<BettercapRunCard>(
        find.byType(BettercapRunCard),
      );
      expect(cards.length, 5);
      expect(cards.map((card) => card.run.id).toList(), [
        'run-0',
        'run-1',
        'run-2',
        'run-3',
        'run-4',
      ]);
      expect(
        find.byKey(const ValueKey<String>('bettercap-run-run-5')),
        findsNothing,
      );

      final open = find.byKey(const ValueKey<String>('bettercap-open-history'));
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pump();

      expect(opened, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el historial vacío y Ver historial sin callback', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await _initializeStopped(harness);
      final before = harness.history.listCalls;

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      final toggle = find.byKey(
        const ValueKey<String>('bettercap-history-toggle'),
      );
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pump();

      expect(find.text('Sin ejecuciones registradas'), findsOneWidget);

      final open = find.byKey(const ValueKey<String>('bettercap-open-history'));
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pump();

      expect(harness.history.listCalls, before + 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el plan largo formatea el reloj con horas', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      final plan = buildBettercapPlan(durationMinutes: 90);
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(plan);
      harness.plan.startOutput = StartBettercapPlanSuccess(
        BettercapExecution(plan: plan, startedAt: DateTime(2026, 10, 30, 12)),
      );
      await harness.startWithHosts(const []);
      await harness.cubit.startPlan();

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(harness.cubit.state.timeLabel, '00:00/1:30:00');
      expect(find.text('Plan: En ejecución · 90 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await harness.cubit.stopEngine();
      await tester.pump();
    });

    testWidgets('muestra el aviso persistente de restauración ARP', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await _initializeStopped(harness);
      harness.cubit.setRestoreWarning(
        'No se pudo confirmar la restauración ARP',
      );

      await tester.pumpWidget(
        wrapView(BettercapSessionView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-session-restore-warning')),
        findsOneWidget,
      );
      expect(
        find.text('No se pudo confirmar la restauración ARP'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
