import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_output.dart';

/// Deletes a saved WiFi profile held by NetworkManager.
abstract interface class IForgetWifiNetworkUseCase {
  Future<ForgetWifiNetworkOutput> execute(ForgetWifiNetworkInput input);
}
