import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/plan_summary.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import '../views/bettercap_views_test_helpers.dart';
import '../cubit/bettercap_cubit_test_fakes.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

const List<BettercapHost> _hosts = [
  BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '10.0.0.1', hostname: 'pc'),
];

void main() {
  group('PlanSummary', () {
    testWidgets('sin plan usa el borrador y los objetivos vivos', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:01');
      harness.cubit.setExportEnabled(true);
      harness.cubit.updateDraft(
        harness.cubit.state.draft.copyWith(durationMinutes: 7),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      await tester.pumpWidget(
        wrapView(PlanSummary(state: harness.cubit.state)),
      );
      await tester.pump();

      expect(find.text('Interfaz:'), findsOneWidget);
      expect(find.text('wlan0'), findsOneWidget);
      expect(find.text('10.0.0.1'), findsOneWidget);
      expect(find.text('7 min'), findsOneWidget);
      expect(find.text('Exportación:'), findsOneWidget);
      expect(find.text('Sí'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('con plan congelado prefiere sus valores', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      final plan = buildBettercapPlan().copyWith(
        techniques: const {
          BettercapTechnique.arpSpoof,
          BettercapTechnique.netSniff,
        },
      );
      final state = harness.cubit.state.copyWith(plan: plan);

      await tester.pumpWidget(wrapView(PlanSummary(state: state)));
      await tester.pump();

      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('192.168.1.20'), findsOneWidget);
      expect(find.text('ARP spoof, Sniff'), findsOneWidget);
      expect(find.text('5 min'), findsOneWidget);
      expect(find.text('No'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
