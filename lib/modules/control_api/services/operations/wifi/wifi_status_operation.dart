import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/i_load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_output.dart';

/// `wifi.status`: active client connection plus the saved WiFi profiles.
final class WifiStatusOperation implements IControlOperation {
  const WifiStatusOperation(this._useCase);

  final ILoadWifiStatusUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'status',
    label: 'Estado de la conexión WiFi',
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
  String get action => 'status';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// The status read runs to completion and does not support cancellation.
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
        LoadWifiStatusInput(interfaceName: interfaceName),
      );
      return switch (output) {
        LoadWifiStatusSuccess(:final status) => Success({
          'connected': status.connected,
          'interface': status.interfaceName,
          'ssid': status.ssid,
          'ip_address': status.ipAddress,
          'saved_connections': status.savedConnections,
        }),
        LoadWifiStatusFailed(:final error) => Failure(error),
      };
    } catch (error) {
      return Failure(
        CouldNotExecute('wifi_status_failed', details: '${error.runtimeType}'),
      );
    }
  }
}
