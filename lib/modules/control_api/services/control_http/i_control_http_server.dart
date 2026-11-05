import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_input.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_output.dart';

/// NDJSON v1 control API exposed over HTTP and WebSocket.
abstract interface class IControlHttpServer {
  /// Binds the configured address/port and starts serving.
  ///
  /// Idempotent: while running it returns the current listener unchanged.
  /// Never throws: failures come back as [StartControlHttpFailed].
  Future<StartControlHttpOutput> start(StartControlHttpInput input);

  /// Stops accepting clients and closes the active control session.
  Future<void> stop();

  /// Whether the listening socket is currently open.
  bool get isRunning;

  /// Real bound port, or `null` when the server is stopped.
  int? get port;

  /// Active scheme (`http`/`https`), or `null` when the server is stopped.
  String? get scheme;
}
