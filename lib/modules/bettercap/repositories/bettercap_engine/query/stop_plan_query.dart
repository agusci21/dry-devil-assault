import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

/// Parada de un plan en ejecución.
final class StopBettercapPlanQuery {
  const StopBettercapPlanQuery({this.reason = BettercapStopReason.manual});

  /// Motivo de la parada (manual, timeout, engineLost, …).
  final BettercapStopReason reason;
}
