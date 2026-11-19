import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_network.dart';

/// Result of scanning the WiFi networks visible to the client adapter.
sealed class ScanWifiNetworksOutput {
  const ScanWifiNetworksOutput();
}

final class ScanWifiNetworksSuccess extends ScanWifiNetworksOutput {
  const ScanWifiNetworksSuccess(this.networks);

  /// Visible networks, deduplicated by the repository.
  final List<WifiNetwork> networks;
}

final class ScanWifiNetworksFailed extends ScanWifiNetworksOutput {
  const ScanWifiNetworksFailed(this.error);

  final AppError error;
}
