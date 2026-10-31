import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_hold_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/review_step.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';

import 'bettercap_views_test_helpers.dart';
import '../cubit/bettercap_cubit_test_fakes.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

const List<BettercapHost> _hosts = [
  BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '10.0.0.1'),
];

BettercapPlan _plan() {
  return buildBettercapPlan().copyWith(
    techniques: const {BettercapTechnique.arpSpoof},
  );
}

Future<BettercapViewHarness> _readyHarness() async {
  final harness = _harness();
  harness.plan.validateOutput = ValidateBettercapPlanSuccess(_plan());
  await harness.startWithHosts(_hosts);
  await harness.cubit.validatePlan();
  return harness;
}

Future<void> _pump(WidgetTester tester, BettercapViewHarness harness) async {
  await tester.pumpWidget(wrapView(BettercapReviewStep(cubit: harness.cubit)));
  await tester.pump();
}

void main() {
  group('BettercapReviewStep', () {
    testWidgets('sin plan congelado pide validar y bloquea el hold', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      await _pump(tester, harness);

      expect(
        find.text('Valida el plan para ver los comandos.'),
        findsOneWidget,
      );
      expect(
        tester.widget<DdHoldButton>(find.byType(DdHoldButton)).enabled,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra resumen, comandos y warning de ARP', (tester) async {
      setLcdViewport(tester);
      final harness = await _readyHarness();
      await _pump(tester, harness);

      expect(
        find.byKey(const ValueKey<String>('bettercap-plan-summary')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-plan-commands')),
        findsOneWidget,
      );
      expect(find.text('net.recon on'), findsOneWidget);
      expect(find.text('arp.spoof on'), findsOneWidget);
      expect(
        find.textContaining('ARP interrumpe la conectividad'),
        findsOneWidget,
      );
      expect(find.text('Exportar eventos: No'), findsOneWidget);
      expect(
        tester.widget<DdHoldButton>(find.byType(DdHoldButton)).enabled,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('el toggle de exportación actualiza el borrador', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = await _readyHarness();
      await _pump(tester, harness);

      final export = find.byKey(const ValueKey<String>('bettercap-export'));
      await tester.ensureVisible(export);
      await tester.pump();
      await tester.tap(export);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(harness.cubit.state.exportEnabled, isTrue);
      expect(harness.cubit.state.draft.exportEvents, isTrue);
      expect(find.text('Exportar eventos: Sí'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mantener inicia el plan y muestra el fallo', (tester) async {
      setLcdViewport(tester);
      final harness = await _readyHarness();
      harness.plan.startOutput = const StartBettercapPlanFailed(
        CouldNotExecute('bettercap_module_start_failed'),
      );
      await _pump(tester, harness);

      final hold = find.byKey(const ValueKey<String>('bettercap-start-hold'));
      await tester.ensureVisible(hold);
      await tester.pump();

      final gesture = await tester.startGesture(tester.getCenter(hold));
      await tester.pump(const Duration(milliseconds: 1600));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(harness.plan.startCalls, 1);
      expect(
        find.text('No se pudo iniciar un módulo del plan'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
