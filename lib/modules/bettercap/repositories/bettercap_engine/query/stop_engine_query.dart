import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

/// Parada ordenada del motor.
final class StopBettercapEngineQuery {
  const StopBettercapEngineQuery({this.reason = BettercapStopReason.manual});

  /// Motivo que se guarda en el historial.
  final BettercapStopReason reason;
}
