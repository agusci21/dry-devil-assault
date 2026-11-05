import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';

/// Runtime snapshot of the own WiFi hotspot.
final class HotspotStatus extends Equatable {
  const HotspotStatus({
    required this.running,
    required this.config,
    this.hasSsh = false,
  });

  /// systemd unit managed by the package. It is started on demand, never
  /// enabled by default.
  static const String unitName = 'dry-devil-hotspot.service';

  /// Whether `hostapd` and `dnsmasq` are active.
  final bool running;

  /// Persisted configuration currently in use.
  final HotspotConfig config;

  /// Whether the SSH server is active, so the operator knows if remote shell
  /// access is available over the hotspot.
  final bool hasSsh;

  /// Pairing URI consumed by the mobile/desktop client.
  Uri toPairingUri({
    int port = HotspotConfig.defaultControlPort,
    bool tls = false,
    String token = '',
  }) {
    return config.toPairingUri(port: port, tls: tls, token: token);
  }

  @override
  List<Object?> get props => [running, config, hasSsh];
}
