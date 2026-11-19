import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/i_load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_status/read_wifi_status_input.dart'
    as service;
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_status/read_wifi_status_output.dart'
    as service;

/// `ILoadWifiStatusUseCase` implementation.
///
/// The status read is read-only: it delegates to [IWifiClientService] and maps
/// its output to the use-case contract.
final class LoadWifiStatusUseCase implements ILoadWifiStatusUseCase {
  LoadWifiStatusUseCase({required IWifiClientService service})
    : _service = service;

  final IWifiClientService _service;

  @override
  Future<LoadWifiStatusOutput> execute(LoadWifiStatusInput input) async {
    final output = await _service.readStatus(
      service.ReadWifiStatusInput(interfaceName: input.interfaceName),
    );
    return switch (output) {
      service.ReadWifiStatusSuccess(:final status) => LoadWifiStatusSuccess(
        status,
      ),
      service.ReadWifiStatusFailed(:final error) => LoadWifiStatusFailed(error),
    };
  }
}
