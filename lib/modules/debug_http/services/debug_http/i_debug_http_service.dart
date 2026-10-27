import 'dart:io';

import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_input.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_output.dart';

/// Binds the embedded HTTP server.
///
/// Injected so tests can simulate bind failures (`SocketException`, unexpected
/// errors) without touching real privileged ports.
typedef HttpServerBinder = Future<HttpServer> Function(String host, int port);

/// Embedded, read-only HTTP console for the in-memory debug log.
///
/// The server lives inside the Flutter process; there is no external service,
/// no TLS, no authentication and no static file serving. It is meant for a
/// trusted LAN only.
abstract interface class IDebugHttpService {
  /// Starts the server, or reuses the running one (idempotent).
  Future<StartDebugHttpOutput> start(StartDebugHttpInput input);

  /// Stops the server and every SSE client. Safe to call more than once.
  Future<void> stop();
}
