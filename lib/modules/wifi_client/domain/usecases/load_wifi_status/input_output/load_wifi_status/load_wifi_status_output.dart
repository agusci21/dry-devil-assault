import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

/// Result of reading the client WiFi status.
sealed class LoadWifiStatusOutput {
  const LoadWifiStatusOutput();
}

final class LoadWifiStatusSuccess extends LoadWifiStatusOutput {
  const LoadWifiStatusSuccess(this.status);

  /// Active connection plus the profiles saved by NetworkManager.
  final WifiStatus status;
}

final class LoadWifiStatusFailed extends LoadWifiStatusOutput {
  const LoadWifiStatusFailed(this.error);

  final AppError error;
}
