/// Input for `IConnectWifiNetworkUseCase`.
final class ConnectWifiNetworkInput {
  const ConnectWifiNetworkInput({
    required this.ssid,
    this.password,
    this.interfaceName,
  });

  /// Network to join.
  final String ssid;

  /// Passphrase forwarded to `nmcli` only. `null` for open networks.
  final String? password;

  /// Optional interface (`ifname`); `null` lets NetworkManager pick.
  final String? interfaceName;
}
