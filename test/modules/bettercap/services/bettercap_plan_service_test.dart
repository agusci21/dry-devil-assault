import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_validator.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/bettercap_plan_service.dart';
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

import '../entities/bettercap_fixtures.dart';
import 'bettercap_service_test_fakes.dart';

BettercapPlanService _service(
  FakeBettercapEngineRepository engineRepository, {
  FakeBettercapSettingsRepository? settingsRepository,
}) {
  return BettercapPlanService(
    engineRepository: engineRepository,
    settingsRepository: settingsRepository ?? FakeBettercapSettingsRepository(),
  );
}

void main() {
  group('BettercapPlanService.validatePlan', () {
    test('congela el plan cuando la validación pasa', () async {
      final service = _service(FakeBettercapEngineRepository());

      final output = await service.validatePlan(
        ValidateBettercapPlanInput(
          draft: testDraft(),
          hosts: [testHost()],
          interfaces: [testInterface()],
          gatewayIpv4: '192.168.1.1',
        ),
      );

      expect(output, isA<ValidateBettercapPlanSuccess>());
      final plan = (output as ValidateBettercapPlanSuccess).plan;
      expect(plan.interfaceName, 'eth0');
      expect(plan.targets, hasLength(1));
      expect(plan.targets.single.ipv4, '192.168.1.20');
      expect(plan.gatewayIpv4, '192.168.1.1');
    });

    test('propaga implicitTargets y omite el tope de objetivos', () async {
      final service = _service(FakeBettercapEngineRepository());
      final hosts = [
        for (var index = 0; index <= BettercapConstants.maxTargets; index++)
          testHost(
            mac: 'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}',
            ipv4: '192.168.1.${index + 1}',
          ),
      ];

      final implicit = await service.validatePlan(
        ValidateBettercapPlanInput(
          draft: testDraft(),
          hosts: hosts,
          implicitTargets: true,
          interfaces: [testInterface()],
        ),
      );
      expect(implicit, isA<ValidateBettercapPlanSuccess>());

      final explicit = await service.validatePlan(
        ValidateBettercapPlanInput(
          draft: testDraft(),
          hosts: hosts,
          interfaces: [testInterface()],
        ),
      );
      expect(explicit, isA<ValidateBettercapPlanFailed>());
      expect(
        (explicit as ValidateBettercapPlanFailed).errors.map(
          (error) => error.code,
        ),
        contains(BettercapValidationCodes.targetsMax),
      );
    });

    test('devuelve todos los errores cuando la validación falla', () async {
      final service = _service(FakeBettercapEngineRepository());

      final output = await service.validatePlan(
        ValidateBettercapPlanInput(
          draft: testDraft(),
          hosts: [],
          interfaces: [testInterface()],
        ),
      );

      expect(output, isA<ValidateBettercapPlanFailed>());
      final failed = output as ValidateBettercapPlanFailed;
      expect(failed.error.code, BettercapValidationCodes.targetsEmpty);
      expect(failed.errors, isNotEmpty);
      expect(failed.errors.first.code, BettercapValidationCodes.targetsEmpty);
    });
  });

  group('BettercapPlanService.startPlan', () {
    test('delega el plan en el repositorio del motor', () async {
      final plan = testPlan();
      final execution = BettercapExecution(
        plan: plan,
        startedAt: DateTime(2026, 10, 30, 12),
      );
      final repository = FakeBettercapEngineRepository()
        ..startPlanResult = Success(execution);

      final output = await _service(repository)
          .startPlan(StartBettercapPlanInput(plan));

      expect(output, isA<StartBettercapPlanSuccess>());
      expect((output as StartBettercapPlanSuccess).execution, same(execution));
      expect(repository.startPlanCalls, 1);
      expect(repository.lastStartPlanQuery?.plan, same(plan));
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapEngineRepository()
        ..startPlanResult = const Failure(CouldNotExecute('plan_start_failed'));

      final output = await _service(repository)
          .startPlan(StartBettercapPlanInput(testPlan()));

      expect(output, isA<StartBettercapPlanFailed>());
      expect(
        (output as StartBettercapPlanFailed).error.code,
        'plan_start_failed',
      );
    });
  });

  group('BettercapPlanService.stopPlan', () {
    test('delega la parada y reenvía el motivo', () async {
      const report = BettercapStopReport(
        reason: BettercapStopReason.timeout,
        restored: false,
        failures: ['arp.spoof'],
      );
      final plan = testPlan();
      final repository = FakeBettercapEngineRepository()
        ..stopPlanResult = const Success(report);

      final output = await _service(repository).stopPlan(
        StopBettercapPlanInput(plan: plan, reason: BettercapStopReason.timeout),
      );

      expect(output, isA<StopBettercapPlanSuccess>());
      expect((output as StopBettercapPlanSuccess).report, report);
      expect(repository.stopPlanCalls, 1);
      expect(repository.lastStopPlanQuery?.reason, BettercapStopReason.timeout);
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapEngineRepository()
        ..stopPlanResult = const Failure(CouldNotExecute('plan_stop_failed'));

      final output = await _service(repository)
          .stopPlan(const StopBettercapPlanInput());

      expect(output, isA<StopBettercapPlanFailed>());
      expect(
        (output as StopBettercapPlanFailed).error.code,
        'plan_stop_failed',
      );
    });
  });

  group('BettercapPlanService.loadDraft', () {
    test('devuelve el borrador guardado', () async {
      final draft = testDraft();
      final settings = FakeBettercapSettingsRepository()
        ..loadResult = Success(draft);

      final output = await _service(
        FakeBettercapEngineRepository(),
        settingsRepository: settings,
      ).loadDraft(const LoadBettercapDraftInput());

      expect(output, isA<LoadBettercapDraftSuccess>());
      expect((output as LoadBettercapDraftSuccess).draft, same(draft));
      expect(settings.loadCalls, 1);
    });

    test('mapea el fallo del repositorio', () async {
      final settings = FakeBettercapSettingsRepository()
        ..loadResult = const Failure(CouldNotExecute('draft_load_failed'));

      final output = await _service(
        FakeBettercapEngineRepository(),
        settingsRepository: settings,
      ).loadDraft(const LoadBettercapDraftInput());

      expect(output, isA<LoadBettercapDraftFailed>());
      expect(
        (output as LoadBettercapDraftFailed).error.code,
        'draft_load_failed',
      );
    });
  });

  group('BettercapPlanService.saveDraft', () {
    test('delega el borrador en el repositorio de settings', () async {
      final draft = testDraft();
      final settings = FakeBettercapSettingsRepository();

      final output = await _service(
        FakeBettercapEngineRepository(),
        settingsRepository: settings,
      ).saveDraft(SaveBettercapDraftInput(draft));

      expect(output, isA<SaveBettercapDraftSuccess>());
      expect(settings.saveCalls, 1);
      expect(settings.lastSaveQuery?.draft, same(draft));
    });

    test('mapea el fallo del repositorio', () async {
      final settings = FakeBettercapSettingsRepository()
        ..saveResult = const Failure(CouldNotExecute('draft_save_failed'));

      final output = await _service(
        FakeBettercapEngineRepository(),
        settingsRepository: settings,
      ).saveDraft(SaveBettercapDraftInput(testDraft()));

      expect(output, isA<SaveBettercapDraftFailed>());
      expect(
        (output as SaveBettercapDraftFailed).error.code,
        'draft_save_failed',
      );
    });
  });
}
