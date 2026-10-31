import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';

/// Resultado de validar un plan.
sealed class ValidateBettercapPlanOutput {
  const ValidateBettercapPlanOutput();
}

final class ValidateBettercapPlanSuccess extends ValidateBettercapPlanOutput {
  const ValidateBettercapPlanSuccess(this.plan);

  /// Plan congelado y listo para ejecutar.
  final BettercapPlan plan;
}

final class ValidateBettercapPlanFailed extends ValidateBettercapPlanOutput {
  const ValidateBettercapPlanFailed(this.error, {this.errors = const []});

  /// Primer error detectado, para mensajes de una línea.
  final AppError error;

  /// Todos los errores detectados, para resaltar los campos afectados.
  final List<AppError> errors;
}
