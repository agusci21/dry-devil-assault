import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';

/// Inicio de un plan congelado.
final class StartBettercapPlanQuery {
  const StartBettercapPlanQuery(this.plan);

  /// Plan ya validado por el servicio/UI.
  final BettercapPlan plan;
}
