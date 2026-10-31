import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';

/// Resultado de arrancar el motor Bettercap.
sealed class StartBettercapEngineOutput {
  const StartBettercapEngineOutput();
}

final class StartBettercapEngineSuccess extends StartBettercapEngineOutput {
  const StartBettercapEngineSuccess(this.engine);

  /// Motor listo y con el canal de eventos conectado.
  final BettercapEngine engine;
}

final class StartBettercapEngineFailed extends StartBettercapEngineOutput {
  const StartBettercapEngineFailed(this.error);

  final AppError error;
}
