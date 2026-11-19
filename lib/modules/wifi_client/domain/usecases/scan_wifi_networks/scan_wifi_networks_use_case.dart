import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/i_scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/scan_wifi_networks/scan_wifi_networks_input.dart'
    as service;
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/scan_wifi_networks/scan_wifi_networks_output.dart'
    as service;

/// `IScanWifiNetworksUseCase` implementation.
///
/// The scan is read-only: it delegates to [IWifiClientService] and maps its
/// output to the use-case contract.
final class ScanWifiNetworksUseCase implements IScanWifiNetworksUseCase {
  ScanWifiNetworksUseCase({required IWifiClientService service})
    : _service = service;

  final IWifiClientService _service;

  @override
  Future<ScanWifiNetworksOutput> execute(ScanWifiNetworksInput input) async {
    final output = await _service.scanNetworks(
      service.ScanWifiNetworksInput(interfaceName: input.interfaceName),
    );
    return switch (output) {
      service.ScanWifiNetworksSuccess(:final networks) =>
        ScanWifiNetworksSuccess(networks),
      service.ScanWifiNetworksFailed(:final error) => ScanWifiNetworksFailed(
        error,
      ),
    };
  }
}
