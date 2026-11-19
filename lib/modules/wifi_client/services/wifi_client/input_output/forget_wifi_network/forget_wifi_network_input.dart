/// Input for `IWifiClientService.forget`.
final class ForgetWifiNetworkInput {
  const ForgetWifiNetworkInput({required this.connectionName});

  /// NetworkManager profile name (`nmcli connection delete <name>`).
  final String connectionName;
}
