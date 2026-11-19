import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_output.dart';

/// Lists the WiFi networks the client adapter can see.
abstract interface class IScanWifiNetworksUseCase {
  Future<ScanWifiNetworksOutput> execute(ScanWifiNetworksInput input);
}
