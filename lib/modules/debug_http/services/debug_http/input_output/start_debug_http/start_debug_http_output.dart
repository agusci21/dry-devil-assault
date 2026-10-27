import 'package:dry_devil/core/errors/app_error.dart';

/// Result of starting the embedded debug HTTP server.
sealed class StartDebugHttpOutput {
  const StartDebugHttpOutput();
}

final class StartDebugHttpSuccess extends StartDebugHttpOutput {
  const StartDebugHttpSuccess({
    required this.host,
    required this.port,
    this.reused = false,
  });

  /// Host the server is bound to.
  final String host;

  /// Actual listening port. Resolved by the OS when `port == 0` was requested.
  final int port;

  /// Whether an already running server was reused instead of binding again.
  final bool reused;
}

final class StartDebugHttpFailed extends StartDebugHttpOutput {
  const StartDebugHttpFailed(this.error);

  final AppError error;
}
