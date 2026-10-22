import 'package:dry_devil/core/errors/app_error.dart';

sealed class SaveHandshakeCaptureOutput {
  const SaveHandshakeCaptureOutput();
}

final class SaveHandshakeCaptureSuccess extends SaveHandshakeCaptureOutput {
  const SaveHandshakeCaptureSuccess();
}

final class SaveHandshakeCaptureFailed extends SaveHandshakeCaptureOutput {
  const SaveHandshakeCaptureFailed(this.error);

  final AppError error;
}
