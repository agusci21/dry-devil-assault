/// Query to delete a saved WiFi profile from NetworkManager.
final class ForgetWifiConnectionQuery {
  const ForgetWifiConnectionQuery({required this.connectionName});

  /// NetworkManager profile name (`nmcli connection delete <name>`).
  final String connectionName;
}
