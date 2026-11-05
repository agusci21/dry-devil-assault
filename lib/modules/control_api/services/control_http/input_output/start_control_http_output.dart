import 'package:dry_devil/core/errors/app_error.dart';

/// Result of starting the HTTP/WebSocket control listener.
sealed class StartControlHttpOutput {
  const StartControlHttpOutput();
}

/// The listener is bound on [port] using [scheme] (`http` or `https`).
final class StartControlHttpSuccess extends StartControlHttpOutput {
  const StartControlHttpSuccess({required this.port, required this.scheme});

  final int port;
  final String scheme;
}

/// The listener could not bind or its TLS material could not be loaded.
final class StartControlHttpFailed extends StartControlHttpOutput {
  const StartControlHttpFailed(this.error);

  final AppError error;
}
