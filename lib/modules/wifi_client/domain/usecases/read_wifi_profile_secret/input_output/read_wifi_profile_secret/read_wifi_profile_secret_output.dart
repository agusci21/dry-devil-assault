import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_profile_secret.dart';

/// Result of reading the credentials of one saved WiFi profile.
sealed class ReadWifiProfileSecretOutput {
  const ReadWifiProfileSecretOutput();
}

final class ReadWifiProfileSecretSuccess extends ReadWifiProfileSecretOutput {
  const ReadWifiProfileSecretSuccess(this.secret);

  final WifiProfileSecret secret;
}

final class ReadWifiProfileSecretFailed extends ReadWifiProfileSecretOutput {
  const ReadWifiProfileSecretFailed(this.error);

  final AppError error;
}
