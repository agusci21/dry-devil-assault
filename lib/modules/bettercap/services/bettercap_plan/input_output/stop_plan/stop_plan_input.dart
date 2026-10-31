import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';

/// Entrada para detener el plan activo.
final class StopBettercapPlanInput {
  const StopBettercapPlanInput({
    this.plan,
    this.reason = BettercapStopReason.manual,
  });

  /// Plan que se detiene; informativo para la UI, el repositorio conoce el
  /// plan activo.
  final BettercapPlan? plan;

  /// Motivo que se registra en el historial.
  final BettercapStopReason reason;
}
