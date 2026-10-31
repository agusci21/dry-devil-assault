import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/execution_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/i_bettercap_plan_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/load_draft/load_draft_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/load_draft/load_draft_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/save_draft/save_draft_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/save_draft/save_draft_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/stop_plan/stop_plan_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/stop_plan/stop_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';

import 'bettercap_views_test_helpers.dart';
import '../cubit/bettercap_cubit_test_fakes.dart';

/// Servicio de plan que retiene el arranque/parada hasta que el test lo libera.
///
/// Validación, borrador e historial delegan en los fakes existentes; solo las
/// operaciones de ejecución se controlan con completers para observar los
/// estados transitorios `starting` y `stopping`.
final class _DeferredPlanService implements IBettercapPlanService {
  final FakeBettercapPlanService base = FakeBettercapPlanService();

  Completer<StartBettercapPlanOutput>? startGate;
  Completer<StopBettercapPlanOutput>? stopGate;

  int startCalls = 0;
  int stopCalls = 0;

  @override
  Future<ValidateBettercapPlanOutput> validatePlan(
    ValidateBettercapPlanInput input,
  ) => base.validatePlan(input);

  @override
  Future<StartBettercapPlanOutput> startPlan(StartBettercapPlanInput input) {
    startCalls++;
    return startGate?.future ?? base.startPlan(input);
  }

  @override
  Future<StopBettercapPlanOutput> stopPlan(StopBettercapPlanInput input) {
    stopCalls++;
    return stopGate?.future ?? base.stopPlan(input);
  }

  @override
  Future<LoadBettercapDraftOutput> loadDraft(LoadBettercapDraftInput input) =>
      base.loadDraft(input);

  @override
  Future<SaveBettercapDraftOutput> saveDraft(SaveBettercapDraftInput input) =>
      base.saveDraft(input);
}

/// Arnés de la vista de ejecución con timers falsos y plan controlable.
final class _ExecutionHarness {
  _ExecutionHarness() {
    cubit = BettercapCubit(
      engineService: engine,
      planService: plan,
      historyService: history,
      timerFactory: timers.call,
    );
  }

  final FakeViewEngine engine = FakeViewEngine();
  final _DeferredPlanService plan = _DeferredPlanService();
  final FakeBettercapHistoryService history = FakeBettercapHistoryService();
  final FakeBettercapTimers timers = FakeBettercapTimers();
  late final BettercapCubit cubit;

  /// Inicia el motor con una interfaz por defecto.
  Future<void> start() async {
    engine.interfacesOutput = const ListBettercapInterfacesSuccess([
      BettercapInterface(
        name: 'eth0',
        ipv4: '192.168.1.10',
        prefixLength: 24,
        mac: '00:11:22:33:44:55',
        isDefault: true,
      ),
    ]);
    engine.refreshOutput = const RefreshBettercapHostsSuccess(
      <BettercapHost>[],
    );
    await cubit.initialize();
    await cubit.startEngine();
  }

  /// Inicia el motor y deja el plan listo para arrancar.
  Future<void> prepare() async {
    plan.base.validateOutput = ValidateBettercapPlanSuccess(_plan());
    await start();
  }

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

BettercapPlan _plan() {
  return buildBettercapPlan().copyWith(
    techniques: const {
      BettercapTechnique.arpSpoof,
      BettercapTechnique.netSniff,
    },
  );
}

BettercapExecution _execution() {
  return BettercapExecution(
    plan: _plan(),
    startedAt: DateTime(2026, 10, 30, 12),
    modules: const [
      BettercapModuleState(name: 'arp.spoof', running: true),
      BettercapModuleState(name: 'net.sniff', running: true),
      BettercapModuleState(name: 'dns.spoof', running: false),
    ],
  );
}

BettercapEvent _event(int seq) {
  return BettercapEvent(
    seq: seq,
    tag: 'sys.log',
    time: DateTime(2026, 10, 30, 12, 1, seq),
    rawJson: '{"n":$seq}',
  );
}

_ExecutionHarness _harness() {
  final harness = _ExecutionHarness();
  addTearDown(harness.dispose);
  return harness;
}

Future<void> _pumpView(
  WidgetTester tester,
  BettercapCubit cubit, {
  VoidCallback? onBackToPlan,
  VoidCallback? onOpenHistory,
}) async {
  await tester.pumpWidget(
    wrapView(
      BettercapExecutionView(
        cubit: cubit,
        onBackToPlan: onBackToPlan,
        onOpenHistory: onOpenHistory,
      ),
    ),
  );
  await tester.pump();
}

/// Deja el cubit en `starting` y devuelve el completer del arranque.
Future<Completer<StartBettercapPlanOutput>> _startPending(
  WidgetTester tester,
  _ExecutionHarness harness,
) async {
  final gate = Completer<StartBettercapPlanOutput>();
  harness.plan.startGate = gate;
  unawaited(harness.cubit.startPlan());
  await tester.pump();
  expect(harness.cubit.state.planPhase, BettercapPlanPhase.starting);
  return gate;
}

/// Arranca el plan y lo deja en ejecución con módulos activos.
Future<void> _running(WidgetTester tester, _ExecutionHarness harness) async {
  final gate = await _startPending(tester, harness);
  gate.complete(StartBettercapPlanSuccess(_execution()));
  await tester.pump();
  expect(harness.cubit.state.planPhase, BettercapPlanPhase.running);
}

Future<void> _finished(
  WidgetTester tester,
  _ExecutionHarness harness, {
  bool restored = true,
}) async {
  await _running(tester, harness);
  final gate = Completer<StopBettercapPlanOutput>();
  harness.plan.stopGate = gate;
  await tester.tap(find.byKey(const ValueKey<String>('bettercap-stop-plan')));
  await tester.pump();
  expect(harness.cubit.state.planPhase, BettercapPlanPhase.stopping);
  gate.complete(
    StopBettercapPlanSuccess(BettercapStopReport(restored: restored)),
  );
  await tester.pump();
  expect(harness.cubit.state.planPhase, BettercapPlanPhase.finished);
}

void main() {
  group('BettercapExecutionView', () {
    testWidgets('sin ejecución muestra el estado vacío', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.start();
      await _pumpView(tester, harness.cubit);

      expect(
        find.byKey(const ValueKey<String>('bettercap-view-execution')),
        findsOneWidget,
      );
      expect(find.text('Sin plan'), findsOneWidget);
      expect(find.text('00:00 / 05:00'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-stop-plan')),
        findsNothing,
      );
      expect(find.text('Sin módulos activos'), findsOneWidget);
      expect(find.text('0/16 objetivos'), findsOneWidget);
      expect(find.text('Sin eventos todavía'), findsOneWidget);
      expect(find.text('No hay una ejecución en curso.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-open-history')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('configurando mantiene el aviso de sin ejecución', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.start();
      harness.cubit.setPlanStep(1);
      await _pumpView(tester, harness.cubit);

      expect(find.text('Configurando'), findsOneWidget);
      expect(find.text('No hay una ejecución en curso.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('iniciando muestra el plan y bloquea detener', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.prepare();
      await _pumpView(tester, harness.cubit);

      final gate = await _startPending(tester, harness);
      await tester.pump();

      expect(find.text('Iniciando'), findsOneWidget);
      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('1/16 objetivos'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-module-arp.spoof')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<DdButton>(
              find.byKey(const ValueKey<String>('bettercap-stop-plan')),
            )
            .onPressed,
        isNull,
      );

      gate.complete(StartBettercapPlanSuccess(_execution()));
      await tester.pump();
      expect(find.text('En ejecución'), findsOneWidget);
      expect(
        tester
            .widget<DdButton>(
              find.byKey(const ValueKey<String>('bettercap-stop-plan')),
            )
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('en ejecución muestra tiempos, chips y últimos 3 eventos', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.prepare();
      await _pumpView(tester, harness.cubit);
      await _running(tester, harness);

      for (var index = 0; index < 133; index++) {
        unawaited(harness.cubit.tick());
      }
      await tester.pump();

      expect(find.text('En ejecución'), findsOneWidget);
      expect(find.text('02:13 / 02:47'), findsOneWidget);
      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('1/16 objetivos'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-module-arp.spoof')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-module-net.sniff')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-module-dns.spoof')),
        findsOneWidget,
      );

      harness.publishEvents([_event(1), _event(2), _event(3), _event(4)]);
      await tester.pump();
      expect(
        harness.timers.fireFor(BettercapConstants.eventBatchInterval),
        isTrue,
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-execution-event-1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-execution-event-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-execution-event-3')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-execution-event-4')),
        findsOneWidget,
      );

      for (var index = 133; index < 3661; index++) {
        unawaited(harness.cubit.tick());
      }
      await tester.pump();
      expect(find.text('1:01:01 / 00:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('detener plan pasa por deteniendo y finaliza con aviso ARP', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      var backTaps = 0;
      var historyTaps = 0;
      await harness.prepare();
      await _pumpView(
        tester,
        harness.cubit,
        onBackToPlan: () => backTaps++,
        onOpenHistory: () => historyTaps++,
      );
      await _running(tester, harness);

      final gate = Completer<StopBettercapPlanOutput>();
      harness.plan.stopGate = gate;
      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-stop-plan')),
      );
      await tester.pump();

      expect(find.text('Deteniendo'), findsOneWidget);
      expect(
        tester
            .widget<DdButton>(
              find.byKey(const ValueKey<String>('bettercap-stop-plan')),
            )
            .onPressed,
        isNull,
      );

      gate.complete(
        StopBettercapPlanSuccess(const BettercapStopReport(restored: false)),
      );
      await tester.pump();

      expect(find.text('Finalizada'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey<String>('bettercap-execution-restore-warning'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('No se pudo confirmar la restauración ARP'),
        findsOneWidget,
      );
      expect(find.text('Resumen final'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-plan-summary')),
        findsOneWidget,
      );

      final back = find.byKey(const ValueKey<String>('bettercap-back-to-plan'));
      await tester.ensureVisible(back);
      await tester.pump();
      await tester.tap(back);
      await tester.pump();
      expect(backTaps, 1);

      final openHistory = find.byKey(
        const ValueKey<String>('bettercap-open-history'),
      );
      await tester.ensureVisible(openHistory);
      await tester.pump();
      await tester.tap(openHistory);
      await tester.pump();
      expect(historyTaps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fallida muestra el error y el resumen final', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.prepare();
      await _pumpView(tester, harness.cubit);

      final gate = await _startPending(tester, harness);
      gate.complete(
        const StartBettercapPlanFailed(
          CouldNotExecute('bettercap_module_start_failed'),
        ),
      );
      await tester.pump();

      expect(find.text('Fallida'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-execution-error')),
        findsOneWidget,
      );
      expect(
        find.text('No se pudo iniciar un módulo del plan'),
        findsOneWidget,
      );
      expect(find.text('Resumen final'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-back-to-plan')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-open-history')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin callbacks navega al plan y al historial', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.prepare();
      await _pumpView(tester, harness.cubit);
      await _finished(tester, harness);

      expect(harness.cubit.state.view, BettercapView.session);

      final back = find.byKey(const ValueKey<String>('bettercap-back-to-plan'));
      await tester.ensureVisible(back);
      await tester.pump();
      await tester.tap(back);
      await tester.pump();
      expect(harness.cubit.state.view, BettercapView.plan);

      final openHistory = find.byKey(
        const ValueKey<String>('bettercap-open-history'),
      );
      await tester.ensureVisible(openHistory);
      await tester.pump();
      await tester.tap(openHistory);
      await tester.pump();
      expect(harness.cubit.state.view, BettercapView.session);
      expect(tester.takeException(), isNull);
    });
  });
}
