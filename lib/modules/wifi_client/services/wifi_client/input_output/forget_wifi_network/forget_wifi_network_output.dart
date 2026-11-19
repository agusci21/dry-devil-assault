import 'package:dry_devil/core/errors/app_error.dart';

/// Result of deleting a saved WiFi profile from NetworkManager.
sealed class ForgetWifiNetworkOutput {
  const ForgetWifiNetworkOutput();
}

final class ForgetWifiNetworkSuccess extends ForgetWifiNetworkOutput {
  const ForgetWifiNetworkSuccess();
}

final class ForgetWifiNetworkFailed extends ForgetWifiNetworkOutput {
  const ForgetWifiNetworkFailed(this.error);

  final AppError error;
}
