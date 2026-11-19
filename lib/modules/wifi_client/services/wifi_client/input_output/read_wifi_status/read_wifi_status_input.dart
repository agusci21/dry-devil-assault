/// Input for `IWifiClientService.readStatus`.
final class ReadWifiStatusInput {
  const ReadWifiStatusInput({this.interfaceName});

  /// Optional interface to report; `null` uses the connected WiFi device.
  final String? interfaceName;
}
