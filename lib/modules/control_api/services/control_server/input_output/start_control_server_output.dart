import 'package:dry_devil/core/errors/app_error.dart';

/// Result of starting the control server.
sealed class StartControlServerOutput {
  const StartControlServerOutput();
}

/// The server is listening on [port] (the real port when input was `0`).
final class StartControlServerSuccess extends StartControlServerOutput {
  const StartControlServerSuccess(this.port);

  final int port;
}

/// The server could not bind.
final class StartControlServerFailed extends StartControlServerOutput {
  const StartControlServerFailed(this.error);

  final AppError error;
}
