import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';

/// Resultado de arrancar un plan.
sealed class StartBettercapPlanOutput {
  const StartBettercapPlanOutput();
}

final class StartBettercapPlanSuccess extends StartBettercapPlanOutput {
  const StartBettercapPlanSuccess(this.execution);

  /// Snapshot de la ejecución en curso.
  final BettercapExecution execution;
}

final class StartBettercapPlanFailed extends StartBettercapPlanOutput {
  const StartBettercapPlanFailed(this.error);

  final AppError error;
}
