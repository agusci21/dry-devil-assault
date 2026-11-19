/// Query to scan for WiFi networks visible to the client adapter.
final class ScanWifiNetworksQuery {
  const ScanWifiNetworksQuery({this.interfaceName});

  /// Optional interface to scan (`ifname`); `null` lets NetworkManager pick.
  final String? interfaceName;
}
