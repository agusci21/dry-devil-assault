/// Input for `ILoadWifiStatusUseCase`.
final class LoadWifiStatusInput {
  const LoadWifiStatusInput({this.interfaceName});

  /// Optional interface to report; `null` uses the connected WiFi device.
  final String? interfaceName;
}
