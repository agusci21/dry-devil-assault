import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_output.dart';

/// Reads the active client WiFi connection and the saved profiles.
abstract interface class ILoadWifiStatusUseCase {
  Future<LoadWifiStatusOutput> execute(LoadWifiStatusInput input);
}
