import 'package:dry_devil/core/result/result.dart';

/// Boundary over the `dry-devil-control` systemd unit.
///
/// The daemon owns the WiFi control API listener in the field deployment, so
/// the app delegates start/stop to it instead of binding the same port twice.
abstract interface class IRemoteAccessDaemon {
  /// Whether the unit is present on this host (`LoadState != not-found`).
  Future<bool> isInstalled();

  /// Whether the unit is currently running.
  Future<bool> isActive();

  /// Restarts the unit so it re-reads the persisted configuration.
  Future<Result<void>> restart();

  /// Whether something is accepting connections on [port].
  Future<bool> isPortListening(int port);
}
