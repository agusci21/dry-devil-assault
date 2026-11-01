import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_validator.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/i_bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/read_draft_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/save_draft_query.dart';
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

/// Implementación de [IBettercapPlanService].
///
/// La validación es pura ([BettercapPlanValidator]); arrancar y detener solo
/// delegan en [IBettercapEngineRepository]. Los puertos ocupados llegan en la
/// entrada: el servicio no hace I/O para descubrirlos.
final class BettercapPlanService implements IBettercapPlanService {
  BettercapPlanService({
    required IBettercapEngineRepository engineRepository,
    required IBettercapSettingsRepository settingsRepository,
  }) : _engineRepository = engineRepository,
       _settingsRepository = settingsRepository;

  final IBettercapEngineRepository _engineRepository;
  final IBettercapSettingsRepository _settingsRepository;

  @override
  Future<ValidateBettercapPlanOutput> validatePlan(
    ValidateBettercapPlanInput input,
  ) async {
    final validation = BettercapPlanValidator.validate(
      BettercapPlanValidationInput(
        draft: input.draft,
        hosts: input.hosts,
        implicitTargets: input.implicitTargets,
        availableInterfaces: input.interfaces,
        busyPorts: input.busyPorts,
        gatewayAvailable: input.gatewayAvailable,
        engineReady: input.engineReady,
        gatewayIpv4: input.gatewayIpv4,
      ),
    );

    final plan = validation.plan;
    if (plan != null) return ValidateBettercapPlanSuccess(plan);

    return ValidateBettercapPlanFailed(
      validation.errors.first,
      errors: validation.errors,
    );
  }

  @override
  Future<StartBettercapPlanOutput> startPlan(
    StartBettercapPlanInput input,
  ) async {
    final result = await _engineRepository.startPlan(
      StartBettercapPlanQuery(input.plan),
    );
    return result.fold(
      onSuccess: StartBettercapPlanSuccess.new,
      onFailure: StartBettercapPlanFailed.new,
    );
  }

  @override
  Future<StopBettercapPlanOutput> stopPlan(StopBettercapPlanInput input) async {
    final result = await _engineRepository.stopPlan(
      StopBettercapPlanQuery(reason: input.reason),
    );
    return result.fold(
      onSuccess: StopBettercapPlanSuccess.new,
      onFailure: StopBettercapPlanFailed.new,
    );
  }

  @override
  Future<LoadBettercapDraftOutput> loadDraft(
    LoadBettercapDraftInput input,
  ) async {
    final result = await _settingsRepository.loadDraft(
      const ReadBettercapDraftQuery(),
    );
    return result.fold(
      onSuccess: LoadBettercapDraftSuccess.new,
      onFailure: LoadBettercapDraftFailed.new,
    );
  }

  @override
  Future<SaveBettercapDraftOutput> saveDraft(
    SaveBettercapDraftInput input,
  ) async {
    final result = await _settingsRepository.saveDraft(
      SaveBettercapDraftQuery(input.draft),
    );
    return result.fold(
      onSuccess: (_) => const SaveBettercapDraftSuccess(),
      onFailure: SaveBettercapDraftFailed.new,
    );
  }
}
