import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_output.dart';

/// Drops the active client WiFi connection.
abstract interface class IDisconnectWifiUseCase {
  Future<DisconnectWifiOutput> execute(DisconnectWifiInput input);
}
