import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';

/// Resultado de detener un plan.
sealed class StopBettercapPlanOutput {
  const StopBettercapPlanOutput();
}

final class StopBettercapPlanSuccess extends StopBettercapPlanOutput {
  const StopBettercapPlanSuccess(this.report);

  /// Informe de parada con el estado de restauración ARP.
  final BettercapStopReport report;
}

final class StopBettercapPlanFailed extends StopBettercapPlanOutput {
  const StopBettercapPlanFailed(this.error);

  final AppError error;
}
