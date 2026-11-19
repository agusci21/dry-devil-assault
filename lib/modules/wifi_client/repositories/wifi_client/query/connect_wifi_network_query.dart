/// Query to join a WiFi network as a client.
final class ConnectWifiNetworkQuery {
  const ConnectWifiNetworkQuery({
    required this.ssid,
    this.password,
    this.interfaceName,
  });

  /// Network to join.
  final String ssid;

  /// Passphrase forwarded as `nmcli` argv. Never persisted nor logged.
  final String? password;

  /// Optional interface (`ifname`); `null` lets NetworkManager pick.
  final String? interfaceName;
}
