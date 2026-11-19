import 'package:dry_devil/core/errors/app_error.dart';

/// Result of joining a WiFi network as a client.
sealed class ConnectWifiNetworkOutput {
  const ConnectWifiNetworkOutput();
}

/// The connection was requested successfully. The password is never echoed.
final class ConnectWifiNetworkSuccess extends ConnectWifiNetworkOutput {
  const ConnectWifiNetworkSuccess();
}

final class ConnectWifiNetworkFailed extends ConnectWifiNetworkOutput {
  const ConnectWifiNetworkFailed(this.error);

  final AppError error;
}
