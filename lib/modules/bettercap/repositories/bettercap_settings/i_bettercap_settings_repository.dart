import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/read_draft_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/save_draft_query.dart';

/// Contrato del último plan saneado (`bettercap_settings`).
///
/// Nunca persiste objetivos ni credenciales.
abstract interface class IBettercapSettingsRepository {
  /// Devuelve el borrador guardado o el default si falta o está corrupto.
  Future<Result<BettercapPlanDraft>> loadDraft([
    ReadBettercapDraftQuery query = const ReadBettercapDraftQuery(),
  ]);

  /// Guarda el borrador saneado. Fallar no debe bloquear la UI.
  Future<Result<void>> saveDraft(SaveBettercapDraftQuery query);
}
