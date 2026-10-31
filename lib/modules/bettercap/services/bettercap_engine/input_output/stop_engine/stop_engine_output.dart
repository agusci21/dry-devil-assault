import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';

/// Resultado de detener el motor Bettercap.
sealed class StopBettercapEngineOutput {
  const StopBettercapEngineOutput();
}

final class StopBettercapEngineSuccess extends StopBettercapEngineOutput {
  const StopBettercapEngineSuccess(this.report);

  /// Informe de parada, incluidos los módulos que no se pudieron apagar.
  final BettercapStopReport report;
}

final class StopBettercapEngineFailed extends StopBettercapEngineOutput {
  const StopBettercapEngineFailed(this.error);

  final AppError error;
}
