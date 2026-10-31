import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de guardar una ejecución terminada.
sealed class SaveBettercapRunOutput {
  const SaveBettercapRunOutput();
}

final class SaveBettercapRunSuccess extends SaveBettercapRunOutput {
  const SaveBettercapRunSuccess();
}

final class SaveBettercapRunFailed extends SaveBettercapRunOutput {
  const SaveBettercapRunFailed(this.error);

  final AppError error;
}
