import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';

/// Entrada para arrancar un plan ya validado.
final class StartBettercapPlanInput {
  const StartBettercapPlanInput(this.plan);

  /// Plan congelado que el repositorio ejecuta.
  final BettercapPlan plan;
}
