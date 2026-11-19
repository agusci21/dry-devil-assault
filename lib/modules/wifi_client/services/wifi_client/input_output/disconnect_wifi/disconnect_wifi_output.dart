import 'package:dry_devil/core/errors/app_error.dart';

/// Result of dropping the active client WiFi connection.
sealed class DisconnectWifiOutput {
  const DisconnectWifiOutput();
}

final class DisconnectWifiSuccess extends DisconnectWifiOutput {
  const DisconnectWifiSuccess();
}

final class DisconnectWifiFailed extends DisconnectWifiOutput {
  const DisconnectWifiFailed(this.error);

  final AppError error;
}
