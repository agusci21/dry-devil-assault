import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';

/// Entrada para leer el historial de ejecuciones.
final class ListBettercapRunsInput {
  const ListBettercapRunsInput({this.limit = BettercapConstants.historyLimit})
    : assert(limit >= 0, 'El límite no puede ser negativo.');

  /// Máximo de ejecuciones devueltas; el repositorio lo acota a
  /// [BettercapConstants.historyLimit].
  final int limit;
}
