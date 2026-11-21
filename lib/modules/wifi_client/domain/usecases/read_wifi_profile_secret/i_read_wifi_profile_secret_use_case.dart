import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/input_output/read_wifi_profile_secret/read_wifi_profile_secret_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/input_output/read_wifi_profile_secret/read_wifi_profile_secret_output.dart';

/// Reads the SSID/security/PSK of a saved NetworkManager profile.
///
/// Used only to build an explicit, encrypted provisioning response for a
/// trusted peer. The secret never leaves this boundary in clear text.
abstract interface class IReadWifiProfileSecretUseCase {
  Future<ReadWifiProfileSecretOutput> execute(ReadWifiProfileSecretInput input);
}
