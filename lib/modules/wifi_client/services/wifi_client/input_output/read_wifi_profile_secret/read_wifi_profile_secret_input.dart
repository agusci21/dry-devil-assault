/// Input for `IWifiClientService.readProfileSecret`.
final class ReadWifiProfileSecretInput {
  const ReadWifiProfileSecretInput({required this.connectionName});

  /// NetworkManager profile name.
  final String connectionName;
}
