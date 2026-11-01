import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/attack_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/technique_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';

import '../cubit/bettercap_cubit_test_fakes.dart';
import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

List<BettercapHost> _hosts(int count) {
  return [
    for (var index = 0; index < count; index++)
      BettercapHost(
        mac: 'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}',
        ipv4: '10.0.0.${index + 1}',
      ),
  ];
}

Future<void> _pumpAttack(
  WidgetTester tester,
  BettercapViewHarness harness,
) async {
  await tester.pumpWidget(wrapView(BettercapAttackView(cubit: harness.cubit)));
  await tester.pump();
}

ValueKey<String> _techniqueKey(BettercapTechnique technique) {
  return ValueKey<String>('bettercap-technique-${technique.id}');
}

void main() {
  group('BettercapAttackView', () {
    testWidgets('muestra ataques y objetivos', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(2));

      await _pumpAttack(tester, harness);

      expect(find.byType(TechniqueCard), findsNWidgets(6));
      expect(find.text('Todos los objetivos (2)'), findsOneWidget);
      expect(find.text('Ningún ataque seleccionado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('resume varios ataques y el filtro de sniff', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));
      harness.cubit.updateDraft(
        const BettercapPlanDraft(sniff: NetSniffOptions(filter: 'tcp port 80')),
      );

      await _pumpAttack(tester, harness);

      expect(find.textContaining('Filtro tcp port 80'), findsOneWidget);

      await tester.tap(find.byKey(_techniqueKey(BettercapTechnique.arpSpoof)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.tap(find.byKey(_techniqueKey(BettercapTechnique.netSniff)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(find.text('2 ataques seleccionados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('con selección explícita muestra la cantidad de objetivos', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(3));
      harness.cubit.deselectAllTargets();
      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:01');

      await _pumpAttack(tester, harness);

      expect(find.text('1 objetivo'), findsOneWidget);
      expect(harness.cubit.state.allTargets, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('alterna ataques y respeta la exclusividad ARP', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));

      await _pumpAttack(tester, harness);

      await tester.tap(find.byKey(_techniqueKey(BettercapTechnique.arpSpoof)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(
        harness.cubit.state.draft.isSelected(BettercapTechnique.arpSpoof),
        isTrue,
      );
      expect(find.text('1 ataque seleccionado'), findsOneWidget);

      await tester.tap(find.byKey(_techniqueKey(BettercapTechnique.arpBan)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(
        harness.cubit.state.draft.isSelected(BettercapTechnique.arpBan),
        isTrue,
      );
      expect(
        harness.cubit.state.draft.isSelected(BettercapTechnique.arpSpoof),
        isFalse,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-attack-ban-warning')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('avisa que DNS spoof aún no configura dominios', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));

      await _pumpAttack(tester, harness);

      final dnsKey = find.byKey(_techniqueKey(BettercapTechnique.dnsSpoof));
      await tester.ensureVisible(dnsKey);
      await tester.pump();
      await tester.tap(dnsKey);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-attack-dns-warning')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('no duplica estado ni acciones de ejecución en el cuerpo', (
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
      await harness.startWithHosts(_hosts(2));

      await _pumpAttack(tester, harness);
      await tester.tap(find.byKey(_techniqueKey(BettercapTechnique.arpSpoof)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      await harness.cubit.startPlan();
      await tester.pump();
      await tester.pump();

      expect(harness.plan.startCalls, 1);
      expect(
        find.byKey(const ValueKey<String>('bettercap-stop-attack')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-attack-status')),
        findsNothing,
      );
      await tester.tap(find.byKey(_techniqueKey(BettercapTechnique.arpBan)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(
        harness.cubit.state.draft.isSelected(BettercapTechnique.arpBan),
        isFalse,
      );
      await harness.cubit.stopPlan();
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra los errores de validación al iniciar', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      final errors = [
        const InvalidOperation('gateway_unavailable'),
        const InvalidOperation('targets_empty'),
      ];
      harness.plan.validateOutput = ValidateBettercapPlanFailed(
        errors.first,
        errors: errors,
      );
      await harness.startWithHosts(const []);

      await _pumpAttack(tester, harness);
      await tester.tap(find.byKey(_techniqueKey(BettercapTechnique.netSniff)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      await harness.cubit.startPlan();
      await tester.pump();
      await tester.pump();

      expect(find.byType(DdAlert), findsOneWidget);
      expect(
        find.textContaining('La interfaz no tiene gateway'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Selecciona al menos un objetivo'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
