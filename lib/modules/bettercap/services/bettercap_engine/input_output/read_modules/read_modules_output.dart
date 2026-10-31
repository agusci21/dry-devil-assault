import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';

/// Resultado de leer el estado de los módulos del motor.
sealed class ReadBettercapModulesOutput {
  const ReadBettercapModulesOutput();
}

final class ReadBettercapModulesSuccess extends ReadBettercapModulesOutput {
  const ReadBettercapModulesSuccess(this.modules);

  /// Estado tolerante de cada módulo consultado.
  final List<BettercapModuleState> modules;
}

final class ReadBettercapModulesFailed extends ReadBettercapModulesOutput {
  const ReadBettercapModulesFailed(this.error);

  final AppError error;
}
