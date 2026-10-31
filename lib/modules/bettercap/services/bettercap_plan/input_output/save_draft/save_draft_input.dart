import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';

/// Entrada para guardar el borrador saneado del plan.
final class SaveBettercapDraftInput {
  const SaveBettercapDraftInput(this.draft);

  /// Borrador a persistir; el codec descarta objetivos y credenciales.
  final BettercapPlanDraft draft;
}
