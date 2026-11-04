import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';

/// NDJSON server that exposes the control API catalog over TCP.
abstract interface class IControlServer {
  /// Binds the configured address/port and starts accepting clients.
  ///
  /// Never throws: bind failures come back as [StartControlServerFailed].
  Future<StartControlServerOutput> start();

  /// Stops accepting clients and closes every open connection.
  Future<void> stop();

  /// Whether the listening socket is currently open.
  bool get isRunning;

  /// Real bound port, or `null` when the server is stopped.
  int? get port;
}
