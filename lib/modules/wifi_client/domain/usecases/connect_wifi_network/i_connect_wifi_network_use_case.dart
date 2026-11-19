import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_output.dart';

/// Joins a WiFi network as a client.
abstract interface class IConnectWifiNetworkUseCase {
  Future<ConnectWifiNetworkOutput> execute(ConnectWifiNetworkInput input);
}
