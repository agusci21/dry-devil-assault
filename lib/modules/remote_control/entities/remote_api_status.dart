import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Snapshot of the remote control API listener and its configuration.
///
/// [running] reflects the real socket state; [port] and [scheme] are `null`
/// while the listener is stopped. [config] is the persisted projection, so the
/// UI always shows what the runtime is actually using.
final class RemoteApiStatus extends Equatable {
  const RemoteApiStatus({
    this.running = false,
    this.port,
    this.scheme,
    this.config = const RemoteAccessConfig(),
  });

  /// Whether the HTTP/WebSocket listener is currently bound.
  final bool running;

  /// Real bound port, or `null` when stopped.
  final int? port;

  /// Active scheme (`http`/`https`), or `null` when stopped.
  final String? scheme;

  /// Configuration the listener was started with.
  final RemoteAccessConfig config;

  @override
  List<Object?> get props => [running, port, scheme, config];
}
