/// Query to drop the active client WiFi connection.
final class DisconnectWifiQuery {
  const DisconnectWifiQuery({this.interfaceName});

  /// Interface to disconnect; `null` resolves the connected WiFi device.
  final String? interfaceName;
}
