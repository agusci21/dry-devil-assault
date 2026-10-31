import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/bettercap_panel.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/shell/components/app_shell/app_shell.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/shell/components/coming_soon/coming_soon.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';

import '../../test_helpers.dart';
import '../bettercap/components/bettercap_panel/cubit/bettercap_cubit_test_fakes.dart';
import '../software/software_test_helpers.dart';

const BettercapInterface _eth0 = BettercapInterface(
  name: 'eth0',
  ipv4: '192.168.1.10',
  prefixLength: 24,
  mac: 'b8:27:eb:12:34:56',
  isDefault: true,
);

/// Cubit Bettercap con servicios falsos listos para `initialize`.
BettercapCubit _fakeBettercapCubit() {
  return BettercapCubit(
    engineService: FakeBettercapEngineService(),
    planService: FakeBettercapPlanService(),
    historyService: FakeBettercapHistoryService(),
  );
}

/// Cubit con el motor ya arrancado, para probar el indicador global.
Future<(BettercapCubit, FakeBettercapEngineService)>
_startedBettercapCubit() async {
  final engine = FakeBettercapEngineService()
    ..listInterfacesOutput = const ListBettercapInterfacesSuccess([_eth0])
    ..startOutput = StartBettercapEngineSuccess(buildBettercapEngine());
  final cubit = BettercapCubit(
    engineService: engine,
    planService: FakeBettercapPlanService(),
    historyService: FakeBettercapHistoryService(),
  );
  await cubit.initialize();
  await cubit.startEngine();
  addTearDown(() async {
    if (!cubit.isClosed) await cubit.close();
  });
  return (cubit, engine);
}

/// Cubit con motor arrancado y un plan listo para validar y ejecutar.
Future<(BettercapCubit, FakeBettercapEngineService, FakeBettercapPlanService)>
_startedBettercapCubitWithPlan() async {
  final plan = buildBettercapPlan();
  final engine = FakeBettercapEngineService()
    ..listInterfacesOutput = const ListBettercapInterfacesSuccess([_eth0])
    ..startOutput = StartBettercapEngineSuccess(buildBettercapEngine());
  final planService = FakeBettercapPlanService()
    ..validateOutput = ValidateBettercapPlanSuccess(plan)
    ..startOutput = StartBettercapPlanSuccess(
      BettercapExecution(plan: plan, startedAt: DateTime(2026, 10, 30, 12)),
    );
  final cubit = BettercapCubit(
    engineService: engine,
    planService: planService,
    historyService: FakeBettercapHistoryService(),
  );
  await cubit.initialize();
  await cubit.startEngine();
  addTearDown(() async {
    if (!cubit.isClosed) await cubit.close();
  });
  return (cubit, engine, planService);
}

void registerIoc({required BettercapCubit bettercapCubit}) {
  final injector = Injector();
  IoCManager.registerDependencies(injector: injector);
  injector.registerFactory<SystemInfoCubit>(
    () => SystemInfoCubit(
      service: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
    ),
  );
  injector.registerFactory<SoftwareRequirementsCubit>(
    () => SoftwareRequirementsCubit(service: FakeSoftwareService()),
  );
  injector.registerFactory<BettercapCubit>(() => bettercapCubit);
}

Widget shell(AppShellCubit cubit) => MaterialApp(
  theme: AppTheme.dark(),
  home: AppShell(cubit: cubit),
);

void main() {
  tearDown(IoCManager.reset);

  testWidgets(
    'lists Bettercap and routes it to the panel without shell header',
    (tester) async {
      setViewport(tester, const Size(1024, 768));
      final bettercapCubit = _fakeBettercapCubit();
      registerIoc(bettercapCubit: bettercapCubit);
      await tester.pumpWidget(
        shell(AppShellCubit(appLifecycle: FakeAppLifecycle())),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(DdButton, 'Bettercap'), findsOneWidget);
      await tester.tap(find.widgetWithText(DdButton, 'Bettercap'));
      await tester.pumpAndSettle();

      expect(find.byType(BettercapPanel), findsOneWidget);
      expect(find.byType(ComingSoon), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('bettercap-panel')),
        findsOneWidget,
      );
      // La cabecera propia reemplaza la del shell: solo un título Bettercap.
      expect(find.text('Bettercap'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shows the global indicator and stops the engine elsewhere', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final (bettercapCubit, engine) = await _startedBettercapCubit();
    registerIoc(bettercapCubit: bettercapCubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.bettercap)
      ..togglePanel();

    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();
    expect(find.byType(BettercapPanel), findsOneWidget);
    expect(find.text('Bettercap activo'), findsNothing);

    shellCubit.select(FeatureOption.home);
    await tester.pumpAndSettle();

    expect(find.text('Bettercap activo'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('bettercap-global-stop')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('bettercap-global-stop')),
    );
    await tester.pumpAndSettle();

    expect(engine.stopCalls, 1);
    expect(find.text('Bettercap activo'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rebuilds when only the plan phase changes off-screen', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final (bettercapCubit, _, plan) = await _startedBettercapCubitWithPlan();
    plan.startOutput = const StartBettercapPlanFailed(
      InvalidOperation('bettercap_module_start_failed'),
    );
    registerIoc(bettercapCubit: bettercapCubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.bettercap)
      ..togglePanel();

    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();
    shellCubit.select(FeatureOption.home);
    await tester.pumpAndSettle();

    await bettercapCubit.startPlan();
    await tester.pumpAndSettle();

    expect(bettercapCubit.state.planPhase, BettercapPlanPhase.failed);
    expect(bettercapCubit.state.enginePhase, BettercapEnginePhase.ready);
    expect(find.byType(BettercapPanel), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
