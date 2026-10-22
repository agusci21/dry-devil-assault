import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';

sealed class FinishHandshakeCaptureOutput {
  const FinishHandshakeCaptureOutput();
}

final class FinishHandshakeCaptureSuccess
    extends FinishHandshakeCaptureOutput {
  const FinishHandshakeCaptureSuccess(this.conversion);

  final HandshakeConversion conversion;
}

final class FinishHandshakeCaptureFailed
    extends FinishHandshakeCaptureOutput {
  const FinishHandshakeCaptureFailed(this.error);

  final AppError error;
}
