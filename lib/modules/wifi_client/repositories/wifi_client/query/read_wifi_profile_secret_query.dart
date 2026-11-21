/// Query for `IWifiClientRepository.readWifiProfileSecret`.
final class ReadWifiProfileSecretQuery {
  const ReadWifiProfileSecretQuery({required this.connectionName});

  /// NetworkManager profile name.
  final String connectionName;
}
