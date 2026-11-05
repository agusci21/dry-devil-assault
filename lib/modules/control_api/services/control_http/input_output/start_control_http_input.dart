/// Input of [IControlHttpServer.start].
///
/// Everything the HTTP/WebSocket adapter needs to bind its listener. The
/// defaults match the field deployment: all interfaces, no TLS and a required
/// bearer token.
final class StartControlHttpInput {
  const StartControlHttpInput({
    this.port = 8780,
    this.useTls = false,
    this.requireAuth = true,
    this.token = '',
    this.bindAddress = '0.0.0.0',
    this.tlsDirectory = '/etc/dry-devil/tls',
  });

  /// TCP port to bind. `0` asks the OS for a free port.
  final int port;

  /// Whether the listener uses TLS (`https`/`wss`).
  final bool useTls;

  /// Whether requests must present the configured bearer token.
  final bool requireAuth;

  /// Shared control token. Empty when the caller disables authentication.
  final String token;

  /// Interface to bind.
  final String bindAddress;

  /// Directory holding `cert.pem` and `key.pem` when [useTls] is enabled.
  final String tlsDirectory;
}
