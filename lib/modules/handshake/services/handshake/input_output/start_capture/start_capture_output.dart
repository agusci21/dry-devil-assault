import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';

sealed class StartHandshakeCaptureOutput {
  const StartHandshakeCaptureOutput();
}

final class StartHandshakeCaptureSuccess
    extends StartHandshakeCaptureOutput {
  const StartHandshakeCaptureSuccess(this.session);

  final HandshakeSession session;
}

final class StartHandshakeCaptureFailed extends StartHandshakeCaptureOutput {
  const StartHandshakeCaptureFailed(this.error);

  final AppError error;
}
