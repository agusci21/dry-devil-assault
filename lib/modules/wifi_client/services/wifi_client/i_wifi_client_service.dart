import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/connect_wifi_network/connect_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/disconnect_wifi/disconnect_wifi_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/disconnect_wifi/disconnect_wifi_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/forget_wifi_network/forget_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/forget_wifi_network/forget_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_status/read_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_status/read_wifi_status_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/scan_wifi_networks/scan_wifi_networks_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/scan_wifi_networks/scan_wifi_networks_output.dart';

/// Atomic operations of the WiFi client adapter.
///
/// The connect policy (monitor-mode guard) belongs to the use case; this
/// contract only delegates to NetworkManager and validates its own inputs.
abstract interface class IWifiClientService {
  Future<ScanWifiNetworksOutput> scanNetworks(ScanWifiNetworksInput input);

  Future<ReadWifiStatusOutput> readStatus(ReadWifiStatusInput input);

  Future<ConnectWifiNetworkOutput> connect(ConnectWifiNetworkInput input);

  Future<DisconnectWifiOutput> disconnect(DisconnectWifiInput input);

  Future<ForgetWifiNetworkOutput> forget(ForgetWifiNetworkInput input);
}
