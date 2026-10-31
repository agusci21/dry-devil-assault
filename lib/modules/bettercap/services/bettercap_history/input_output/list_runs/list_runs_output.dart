import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';

/// Resultado de leer el historial de ejecuciones.
sealed class ListBettercapRunsOutput {
  const ListBettercapRunsOutput();
}

final class ListBettercapRunsSuccess extends ListBettercapRunsOutput {
  const ListBettercapRunsSuccess(this.runs);

  /// Ejecuciones válidas, de la más reciente a la más antigua.
  final List<BettercapRun> runs;
}

final class ListBettercapRunsFailed extends ListBettercapRunsOutput {
  const ListBettercapRunsFailed(this.error);

  final AppError error;
}
