import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/i_disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/disconnect_wifi/disconnect_wifi_input.dart'
    as service;
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/disconnect_wifi/disconnect_wifi_output.dart'
    as service;

/// `IDisconnectWifiUseCase` implementation.
///
/// Delegates to [IWifiClientService] and maps its output to the use-case
/// contract.
final class DisconnectWifiUseCase implements IDisconnectWifiUseCase {
  DisconnectWifiUseCase({required IWifiClientService service})
    : _service = service;

  final IWifiClientService _service;

  @override
  Future<DisconnectWifiOutput> execute(DisconnectWifiInput input) async {
    final output = await _service.disconnect(
      service.DisconnectWifiInput(interfaceName: input.interfaceName),
    );
    return switch (output) {
      service.DisconnectWifiSuccess() => const DisconnectWifiSuccess(),
      service.DisconnectWifiFailed(:final error) => DisconnectWifiFailed(error),
    };
  }
}
