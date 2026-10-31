import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';

/// Resultado de cargar el último borrador saneado.
sealed class LoadBettercapDraftOutput {
  const LoadBettercapDraftOutput();
}

final class LoadBettercapDraftSuccess extends LoadBettercapDraftOutput {
  const LoadBettercapDraftSuccess(this.draft);

  /// Borrador guardado o los valores por defecto.
  final BettercapPlanDraft draft;
}

final class LoadBettercapDraftFailed extends LoadBettercapDraftOutput {
  const LoadBettercapDraftFailed(this.error);

  final AppError error;
}
