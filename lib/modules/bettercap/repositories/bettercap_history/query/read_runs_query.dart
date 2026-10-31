import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';

/// Lectura del historial de ejecuciones ordenado por `startedAt` descendente.
final class ReadBettercapRunsQuery {
  const ReadBettercapRunsQuery({this.limit = BettercapConstants.historyLimit})
    : assert(limit >= 0, 'El límite no puede ser negativo.');

  /// Máximo de ejecuciones devueltas. Se acota a [BettercapConstants.historyLimit].
  final int limit;
}
