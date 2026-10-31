import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

/// Entrada para detener el motor Bettercap.
final class StopBettercapEngineInput {
  const StopBettercapEngineInput({this.reason = BettercapStopReason.manual});

  /// Motivo que se registra en el historial.
  final BettercapStopReason reason;
}
