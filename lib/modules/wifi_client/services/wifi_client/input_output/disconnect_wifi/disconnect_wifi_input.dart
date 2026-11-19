/// Input for `IWifiClientService.disconnect`.
final class DisconnectWifiInput {
  const DisconnectWifiInput({this.interfaceName});

  /// Interface to disconnect; `null` resolves the connected WiFi device.
  final String? interfaceName;
}
