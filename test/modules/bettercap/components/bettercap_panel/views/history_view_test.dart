import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/history_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/run_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_output.dart';

import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

BettercapRun _run(
  int index, {
  String? interfaceName,
  int durationSeconds = 300,
  BettercapStopReason reason = BettercapStopReason.manual,
  BettercapRunResult result = BettercapRunResult.stopped,
  Set<BettercapTechnique> techniques = const {BettercapTechnique.arpSpoof},
  String? exportPath,
}) {
  final startedAt = DateTime(2026, 10, 30, 12, index);
  return BettercapRun(
    id: 'run-$index',
    startedAt: startedAt,
    endedAt: startedAt.add(Duration(seconds: durationSeconds)),
    interfaceName: interfaceName ?? 'eth0',
    targets: const [
      BettercapRunTarget(
        mac: 'aa:bb:cc:dd:ee:01',
        ipv4: '192.168.1.20',
        hostname: 'host-20',
      ),
    ],
    techniques: techniques,
    durationSeconds: durationSeconds,
    reason: reason,
    result: result,
    eventCounts: const {'endpoint.new': 3},
    exportPath: exportPath,
  );
}

Future<BettercapViewHarness> _withHistory(List<BettercapRun> runs) async {
  final harness = _harness();
  harness.history.listOutput = ListBettercapRunsSuccess(runs);
  await harness.cubit.initialize();
  return harness;
}

void main() {
  group('BettercapHistoryView', () {
    testWidgets('lista las ejecuciones en orden con todos sus campos', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = await _withHistory([
        _run(0, exportPath: '/var/log/dry_devil/bettercap/run-0.jsonl'),
        _run(
          1,
          interfaceName: 'wlan0',
          durationSeconds: 65,
          reason: BettercapStopReason.timeout,
          result: BettercapRunResult.failed,
          techniques: const {BettercapTechnique.netSniff},
        ),
      ]);

      await tester.pumpWidget(
        wrapView(BettercapHistoryView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-view-history')),
        findsOneWidget,
      );
      expect(find.text('Historial (2)'), findsOneWidget);

      final cards = tester.widgetList<BettercapRunCard>(
        find.byType(BettercapRunCard),
      );
      expect(cards.map((card) => card.run.id).toList(), ['run-0', 'run-1']);

      expect(
        find.byKey(const ValueKey<String>('bettercap-run-run-0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-run-run-1')),
        findsOneWidget,
      );
      expect(find.text('30/10/2026 12:00'), findsOneWidget);
      expect(find.text('eth0 · 05:00'), findsOneWidget);
      expect(find.text('Motivo: Manual · 1 objetivo'), findsOneWidget);
      expect(find.text('Técnicas: ARP spoof'), findsOneWidget);
      expect(
        find.text('Exportado: /var/log/dry_devil/bettercap/run-0.jsonl'),
        findsOneWidget,
      );
      expect(find.text('wlan0 · 01:05'), findsOneWidget);
      expect(find.text('Motivo: Tiempo agotado · 1 objetivo'), findsOneWidget);
      expect(find.text('Técnicas: Sniff'), findsOneWidget);
      expect(find.text('Fallido'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('limita la lista a cincuenta ejecuciones', (tester) async {
      setLcdViewport(tester);
      final harness = await _withHistory([
        for (var index = 0; index < 60; index++) _run(index),
      ]);

      await tester.pumpWidget(
        wrapView(BettercapHistoryView(cubit: harness.cubit)),
      );
      await tester.pump();

      final cards = tester.widgetList<BettercapRunCard>(
        find.byType(BettercapRunCard),
      );
      expect(cards.length, 50);
      expect(cards.first.run.id, 'run-0');
      expect(cards.last.run.id, 'run-49');
      expect(find.text('Historial (50)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra el estado vacío', (tester) async {
      setLcdViewport(tester);
      final harness = await _withHistory(const []);

      await tester.pumpWidget(
        wrapView(BettercapHistoryView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Historial (0)'), findsOneWidget);
      expect(find.text('Sin ejecuciones registradas'), findsOneWidget);
      expect(
        find.text('Las ejecuciones aparecerán al terminar un plan.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('vuelve por callback', (tester) async {
      setLcdViewport(tester);
      final harness = await _withHistory(const []);
      var backs = 0;

      await tester.pumpWidget(
        wrapView(
          BettercapHistoryView(cubit: harness.cubit, onBack: () => backs++),
        ),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-history-back')),
      );
      await tester.pump();

      expect(backs, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin callback vuelve a la vista Sesión', (tester) async {
      setLcdViewport(tester);
      final harness = await _withHistory(const []);

      await tester.pumpWidget(
        wrapView(BettercapHistoryView(cubit: harness.cubit)),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-history-back')),
      );
      await tester.pump();

      expect(harness.cubit.state.view, BettercapView.session);
      expect(tester.takeException(), isNull);
    });
  });
}
