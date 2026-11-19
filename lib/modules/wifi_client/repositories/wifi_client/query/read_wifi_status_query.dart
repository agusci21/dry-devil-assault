/// Query to read the current client WiFi status.
final class ReadWifiStatusQuery {
  const ReadWifiStatusQuery({this.interfaceName});

  /// Optional interface to report; `null` uses the connected WiFi device.
  final String? interfaceName;
}
