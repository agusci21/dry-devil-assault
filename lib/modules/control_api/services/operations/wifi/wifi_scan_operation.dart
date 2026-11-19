import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/i_scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_output.dart';

/// `wifi.scan`: lists the networks visible to the client WiFi adapter.
final class WifiScanOperation implements IControlOperation {
  const WifiScanOperation(this._useCase);

  final IScanWifiNetworksUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'scan',
    label: 'Escanear redes WiFi',
    arguments: [
      ControlArgumentSchema(
        name: 'interface',
        label: 'Interfaz',
        type: ControlArgumentType.string,
      ),
    ],
  );

  @override
  String get module => 'wifi';

  @override
  String get action => 'scan';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// The scan runs to completion and does not support cancellation.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    String? interfaceName;
    if (context.arguments.contains('interface')) {
      final interfaceResult = context.arguments.string('interface');
      if (interfaceResult is Failure<String>) {
        return Failure(interfaceResult.error);
      }
      interfaceName = (interfaceResult as Success<String>).value;
    }

    try {
      final output = await _useCase.execute(
        ScanWifiNetworksInput(interfaceName: interfaceName),
      );
      return switch (output) {
        ScanWifiNetworksSuccess(:final networks) => Success({
          'networks': [
            for (final network in networks)
              {
                'ssid': network.ssid,
                'bssid': network.bssid,
                'signal': network.signal,
                'security': network.security,
                'channel': network.channel,
                'in_use': network.inUse,
                'saved': network.saved,
                'open': network.isOpen,
              },
          ],
          'count': networks.length,
        }),
        ScanWifiNetworksFailed(:final error) => Failure(error),
      };
    } catch (error) {
      return Failure(
        CouldNotExecute('wifi_scan_failed', details: '${error.runtimeType}'),
      );
    }
  }
}
