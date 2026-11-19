/// Input for `IScanWifiNetworksUseCase`.
final class ScanWifiNetworksInput {
  const ScanWifiNetworksInput({this.interfaceName});

  /// Optional interface to scan (`ifname`); `null` lets NetworkManager pick.
  final String? interfaceName;
}
