import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';

/// Entrada para guardar una ejecución terminada.
final class SaveBettercapRunInput {
  const SaveBettercapRunInput(this.run);

  /// Ejecución a persistir (upsert por id).
  final BettercapRun run;
}
