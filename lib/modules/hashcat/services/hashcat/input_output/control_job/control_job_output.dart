import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de pausar, reanudar o detener el run activo.
sealed class ControlHashcatJobOutput {
  const ControlHashcatJobOutput();
}

final class HashcatControlSuccess extends ControlHashcatJobOutput {
  const HashcatControlSuccess();
}

final class HashcatControlFailed extends ControlHashcatJobOutput {
  const HashcatControlFailed(this.error);

  final AppError error;
}
