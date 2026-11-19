import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/i_forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/forget_wifi_network/forget_wifi_network_input.dart'
    as service;
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/forget_wifi_network/forget_wifi_network_output.dart'
    as service;

/// `IForgetWifiNetworkUseCase` implementation.
///
/// Delegates to [IWifiClientService]; Dry Devil keeps no profile of its own, so
/// only NetworkManager state changes.
final class ForgetWifiNetworkUseCase implements IForgetWifiNetworkUseCase {
  ForgetWifiNetworkUseCase({required IWifiClientService service})
    : _service = service;

  final IWifiClientService _service;

  @override
  Future<ForgetWifiNetworkOutput> execute(ForgetWifiNetworkInput input) async {
    final output = await _service.forget(
      service.ForgetWifiNetworkInput(connectionName: input.connectionName),
    );
    return switch (output) {
      service.ForgetWifiNetworkSuccess() => const ForgetWifiNetworkSuccess(),
      service.ForgetWifiNetworkFailed(:final error) => ForgetWifiNetworkFailed(
        error,
      ),
    };
  }
}
