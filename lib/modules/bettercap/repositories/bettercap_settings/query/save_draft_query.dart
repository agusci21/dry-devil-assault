import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';

/// Persiste el borrador saneado del último plan.
final class SaveBettercapDraftQuery {
  const SaveBettercapDraftQuery(this.draft);

  /// Borrador a guardar; el codec descarta objetivos y credenciales.
  final BettercapPlanDraft draft;
}
