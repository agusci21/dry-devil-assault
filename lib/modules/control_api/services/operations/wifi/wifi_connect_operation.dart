import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/i_connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_output.dart';

/// `wifi.connect`: joins a network as a client.
///
/// The passphrase is forwarded to the use case only: it never appears in the
/// output, an error detail or a log line.
final class WifiConnectOperation implements IControlOperation {
  const WifiConnectOperation(this._useCase);

  final IConnectWifiNetworkUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'connect',
    label: 'Conectar a red WiFi',
    arguments: [
      ControlArgumentSchema(
        name: 'ssid',
        label: 'SSID',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'password',
        label: 'Contraseña',
        type: ControlArgumentType.string,
      ),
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
  String get action => 'connect';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// The connection runs to completion and does not support cancellation.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final ssidResult = context.arguments.string('ssid');
    if (ssidResult is Failure<String>) return Failure(ssidResult.error);
    final ssid = (ssidResult as Success<String>).value;

    String? password;
    if (context.arguments.contains('password')) {
      final passwordResult = context.arguments.string('password');
      if (passwordResult is Failure<String>) {
        return Failure(passwordResult.error);
      }
      password = (passwordResult as Success<String>).value;
    }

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
        ConnectWifiNetworkInput(
          ssid: ssid,
          password: password,
          interfaceName: interfaceName,
        ),
      );
      return switch (output) {
        ConnectWifiNetworkSuccess() => Success({
          'connected': true,
          'ssid': ssid,
        }),
        ConnectWifiNetworkFailed(:final error) => Failure(error),
      };
    } catch (error) {
      // Only the exception type is kept: the raw message could echo the argv
      // and therefore the passphrase.
      return Failure(
        CouldNotExecute('wifi_connect_failed', details: '${error.runtimeType}'),
      );
    }
  }
}
