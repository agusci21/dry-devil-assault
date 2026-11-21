import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/i_read_wifi_profile_secret_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/input_output/read_wifi_profile_secret/read_wifi_profile_secret_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/input_output/read_wifi_profile_secret/read_wifi_profile_secret_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_profile_secret/read_wifi_profile_secret_input.dart'
    as service;
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_profile_secret/read_wifi_profile_secret_output.dart'
    as service;

/// `IReadWifiProfileSecretUseCase` implementation.
///
/// Delegates to the WiFi service and maps its output. It does not transform or
/// expose the passphrase.
final class ReadWifiProfileSecretUseCase
    implements IReadWifiProfileSecretUseCase {
  ReadWifiProfileSecretUseCase({required IWifiClientService service})
    : _service = service;

  final IWifiClientService _service;

  @override
  Future<ReadWifiProfileSecretOutput> execute(
    ReadWifiProfileSecretInput input,
  ) async {
    final output = await _service.readProfileSecret(
      service.ReadWifiProfileSecretInput(connectionName: input.connectionName),
    );
    return switch (output) {
      service.ReadWifiProfileSecretSuccess(:final secret) =>
        ReadWifiProfileSecretSuccess(secret),
      service.ReadWifiProfileSecretFailed(:final error) =>
        ReadWifiProfileSecretFailed(error),
    };
  }
}
