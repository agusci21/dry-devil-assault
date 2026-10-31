import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_hold_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/plan_wizard_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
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

List<BettercapHost> _hosts(int count) {
  return [
    for (var index = 0; index < count; index++)
      BettercapHost(
        mac: _mac(index),
        ipv4: '10.0.0.${index + 1}',
        hostname: 'host${index + 1}',
      ),
  ];
}

String _mac(int index) => 'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}';

BettercapPlan _plan({Set<BettercapTechnique> techniques = const {}}) {
  return buildBettercapPlan().copyWith(techniques: techniques);
}

bool _nextEnabled(WidgetTester tester) {
  final button = tester.widget<DdButton>(
    find.byKey(const ValueKey<String>('bettercap-plan-next')),
  );
  return button.onPressed != null;
}

Future<void> _pumpWizard(
  WidgetTester tester,
  BettercapViewHarness harness,
) async {
  await tester.pumpWidget(
    wrapView(BettercapPlanWizardView(cubit: harness.cubit)),
  );
  await tester.pump();
}

void main() {
  group('BettercapPlanWizardView', () {
    testWidgets('recorre los cinco pasos habilitando Siguiente por paso', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(
        _plan(techniques: {BettercapTechnique.arpSpoof}),
      );
      await harness.startWithHosts(_hosts(2));
      await _pumpWizard(tester, harness);

      expect(find.text('Paso 1/5'), findsOneWidget);
      expect(_nextEnabled(tester), isTrue);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-next')),
      );
      await tester.pump();
      expect(find.text('Paso 2/5'), findsOneWidget);
      expect(_nextEnabled(tester), isFalse);

      harness.cubit.toggleTarget(_mac(0));
      await tester.pump();
      expect(_nextEnabled(tester), isTrue);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-next')),
      );
      await tester.pump();
      expect(find.text('Paso 3/5'), findsOneWidget);
      expect(_nextEnabled(tester), isFalse);

      harness.cubit.toggleTechnique(BettercapTechnique.arpSpoof);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(_nextEnabled(tester), isTrue);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-next')),
      );
      await tester.pump();
      expect(find.text('Paso 4/5'), findsOneWidget);
      expect(_nextEnabled(tester), isTrue);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-next')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paso 5/5'), findsOneWidget);
      expect(_nextEnabled(tester), isFalse);
      expect(find.text('Mantener para iniciar'), findsOneWidget);
      expect(harness.plan.validateCalls, greaterThanOrEqualTo(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('el selector directo salta al paso indicado', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));
      await _pumpWizard(tester, harness);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-step-3')),
      );
      await tester.pump();

      expect(find.text('Paso 4/5'), findsOneWidget);
      expect(find.text('Parámetros'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-step-0')),
      );
      await tester.pump();

      expect(find.text('Paso 1/5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la revisión valida y muestra los comandos', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(
        _plan(techniques: {BettercapTechnique.arpSpoof}),
      );
      await harness.startWithHosts(_hosts(1));
      harness.cubit.setPlanStep(4);

      await tester.pumpWidget(
        wrapView(BettercapPlanWizardView(cubit: harness.cubit)),
      );
      await tester.pumpAndSettle();

      expect(harness.plan.validateCalls, 1);
      expect(
        find.byKey(const ValueKey<String>('bettercap-plan-commands')),
        findsOneWidget,
      );
      expect(find.text('net.recon on'), findsOneWidget);
      expect(find.text('arp.spoof on'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('valida dominios DNS y puertos de proxy en el paso 4', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));
      harness.cubit.setPlanStep(3);
      await _pumpWizard(tester, harness);

      BettercapPlanDraft draft({
        required Set<BettercapTechnique> techniques,
        DnsSpoofOptions dns = const DnsSpoofOptions(),
        ProxyOptions http = ProxyOptions.httpDefaults,
        ProxyOptions https = ProxyOptions.httpsDefaults,
      }) {
        return BettercapPlanDraft(
          techniques: techniques,
          dns: dns,
          http: http,
          https: https,
        );
      }

      harness.cubit.updateDraft(
        draft(
          techniques: const {BettercapTechnique.dnsSpoof},
          dns: const DnsSpoofOptions(domains: []),
        ),
      );
      await tester.pump();
      expect(_nextEnabled(tester), isFalse);

      harness.cubit.updateDraft(
        draft(
          techniques: const {BettercapTechnique.dnsSpoof},
          dns: const DnsSpoofOptions(
            domains: ['lab.test', 'lab.test', 'lab.test', 'lab.test'],
          ),
        ),
      );
      await tester.pump();
      expect(_nextEnabled(tester), isFalse);

      harness.cubit.updateDraft(
        draft(
          techniques: const {BettercapTechnique.dnsSpoof},
          dns: const DnsSpoofOptions(domains: ['evil.test']),
        ),
      );
      await tester.pump();
      expect(_nextEnabled(tester), isFalse);

      harness.cubit.updateDraft(
        draft(
          techniques: const {BettercapTechnique.httpProxy},
          http: const ProxyOptions(port: 9999),
        ),
      );
      await tester.pump();
      expect(_nextEnabled(tester), isFalse);

      harness.cubit.updateDraft(
        draft(
          techniques: const {BettercapTechnique.httpsProxy},
          https: const ProxyOptions(port: 9999),
        ),
      );
      await tester.pump();
      expect(_nextEnabled(tester), isFalse);

      harness.cubit.updateDraft(
        draft(
          techniques: const {
            BettercapTechnique.httpProxy,
            BettercapTechnique.httpsProxy,
          },
          http: const ProxyOptions(port: 8080),
          https: const ProxyOptions(port: 8083),
        ),
      );
      await tester.pump();
      expect(_nextEnabled(tester), isTrue);

      // Deja vencer el debounce de persistencia del borrador.
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('notifica onExecution al arrancar el plan', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      final plan = _plan(techniques: const {BettercapTechnique.arpSpoof});
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(plan);
      harness.plan.startOutput = StartBettercapPlanSuccess(
        BettercapExecution(plan: plan, startedAt: DateTime(2026, 10, 30, 12)),
      );
      await harness.startWithHosts(_hosts(1));
      var executions = 0;

      await tester.pumpWidget(
        wrapView(
          BettercapPlanWizardView(
            cubit: harness.cubit,
            onExecution: () => executions++,
          ),
        ),
      );
      await tester.pump();

      await harness.cubit.startPlan();
      await tester.pump();

      expect(executions, 1);
      await harness.cubit.stopAll();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('el hold está deshabilitado sin plan válido', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.plan.validateOutput = const ValidateBettercapPlanFailed(
        InvalidOperation('targets_empty'),
      );
      await harness.startWithHosts(_hosts(1));
      harness.cubit.setPlanStep(4);

      await tester.pumpWidget(
        wrapView(BettercapPlanWizardView(cubit: harness.cubit)),
      );
      await tester.pumpAndSettle();

      final hold = tester.widget<DdHoldButton>(find.byType(DdHoldButton));
      expect(hold.enabled, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el hold invoca startPlan', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(_plan());
      await harness.startWithHosts(_hosts(1));
      harness.cubit.setPlanStep(4);

      await tester.pumpWidget(
        wrapView(BettercapPlanWizardView(cubit: harness.cubit)),
      );
      await tester.pumpAndSettle();

      final hold = find.byKey(const ValueKey<String>('bettercap-start-hold'));
      await tester.ensureVisible(hold);
      await tester.pumpAndSettle();
      expect(
        tester.widget<DdHoldButton>(find.byType(DdHoldButton)).enabled,
        isTrue,
      );

      final gesture = await tester.startGesture(tester.getCenter(hold));
      await tester.pump(const Duration(milliseconds: 1600));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(harness.plan.startCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra los errores de validación en la revisión', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      harness.plan.validateOutput = const ValidateBettercapPlanFailed(
        InvalidOperation('targets_empty'),
        errors: [
          InvalidOperation('targets_empty'),
          InvalidOperation('techniques_empty'),
        ],
      );
      await harness.startWithHosts(_hosts(1));
      harness.cubit.setPlanStep(4);

      await tester.pumpWidget(
        wrapView(BettercapPlanWizardView(cubit: harness.cubit)),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('bettercap-plan-errors')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Selecciona al menos un objetivo'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Selecciona al menos una técnica'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
