import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';

/// Persiste (upsert por id) una ejecución terminada.
final class SaveBettercapRunQuery {
  const SaveBettercapRunQuery(this.run);

  /// Ejecución a guardar.
  final BettercapRun run;
}
