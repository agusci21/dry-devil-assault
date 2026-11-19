import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

/// Result of reading the client WiFi status.
sealed class ReadWifiStatusOutput {
  const ReadWifiStatusOutput();
}

final class ReadWifiStatusSuccess extends ReadWifiStatusOutput {
  const ReadWifiStatusSuccess(this.status);

  /// Active connection plus the profiles saved by NetworkManager.
  final WifiStatus status;
}

final class ReadWifiStatusFailed extends ReadWifiStatusOutput {
  const ReadWifiStatusFailed(this.error);

  final AppError error;
}
