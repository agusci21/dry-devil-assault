import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/i_disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_output.dart';

/// `wifi.disconnect`: drops the active client WiFi connection.
final class WifiDisconnectOperation implements IControlOperation {
  const WifiDisconnectOperation(this._useCase);

  final IDisconnectWifiUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'disconnect',
    label: 'Desconectar WiFi',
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
  String get action => 'disconnect';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// The disconnect runs to completion and does not support cancellation.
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
        DisconnectWifiInput(interfaceName: interfaceName),
      );
      return switch (output) {
        DisconnectWifiSuccess() => const Success({'disconnected': true}),
        DisconnectWifiFailed(:final error) => Failure(error),
      };
    } catch (error) {
      return Failure(
        CouldNotExecute(
          'wifi_disconnect_failed',
          details: '${error.runtimeType}',
        ),
      );
    }
  }
}
