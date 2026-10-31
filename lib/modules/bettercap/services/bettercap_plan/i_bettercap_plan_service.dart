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

/// Casos de uso del plan de Bettercap.
///
/// El servicio valida y delega la ejecución en el repositorio del motor; nunca
/// construye comandos.
abstract interface class IBettercapPlanService {
  /// Valida el borrador y devuelve el plan congelado.
  Future<ValidateBettercapPlanOutput> validatePlan(
    ValidateBettercapPlanInput input,
  );

  /// Arranca un plan ya validado.
  Future<StartBettercapPlanOutput> startPlan(StartBettercapPlanInput input);

  /// Detiene el plan activo.
  Future<StopBettercapPlanOutput> stopPlan(StopBettercapPlanInput input);

  /// Carga el último borrador saneado.
  Future<LoadBettercapDraftOutput> loadDraft(LoadBettercapDraftInput input);

  /// Guarda el borrador saneado.
  Future<SaveBettercapDraftOutput> saveDraft(SaveBettercapDraftInput input);
}
