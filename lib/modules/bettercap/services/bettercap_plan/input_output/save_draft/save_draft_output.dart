import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de guardar el borrador saneado.
sealed class SaveBettercapDraftOutput {
  const SaveBettercapDraftOutput();
}

final class SaveBettercapDraftSuccess extends SaveBettercapDraftOutput {
  const SaveBettercapDraftSuccess();
}

final class SaveBettercapDraftFailed extends SaveBettercapDraftOutput {
  const SaveBettercapDraftFailed(this.error);

  final AppError error;
}
