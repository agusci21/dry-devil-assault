import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/stop/stop_remote_access_input.dart';

/// Orchestrates the HTTP/WebSocket control listener lifecycle.
///
/// It is the only component that combines the persisted configuration with the
/// `IControlHttpServer` state; neither the UI nor the bootstrap needs to know
/// how ports, TLS or tokens are resolved.
abstract interface class IRemoteAccessRuntime {
  /// Reads the listener state and the persisted configuration.
  Future<RemoteApiStatusOutput> status(RemoteApiStatusInput input);

  /// Persists [ApplyRemoteAccessInput.config] and applies it to the listener.
  ///
  /// When disabled it stops the listener; when enabled it stops any previous
  /// instance (so token/TLS/port changes take effect) and starts a new one. A
  /// missing token is generated before persisting when authentication is on.
  Future<RemoteApiStatusOutput> apply(ApplyRemoteAccessInput input);

  /// Stops the listener without changing the persisted configuration.
  Future<RemoteApiStatusOutput> stop(StopRemoteAccessInput input);
}
