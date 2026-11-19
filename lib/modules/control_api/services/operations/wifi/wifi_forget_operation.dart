import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/i_forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_output.dart';

/// `wifi.forget`: deletes a saved NetworkManager WiFi profile.
final class WifiForgetOperation implements IControlOperation {
  const WifiForgetOperation(this._useCase);

  final IForgetWifiNetworkUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'forget',
    label: 'Olvidar red WiFi',
    arguments: [
      ControlArgumentSchema(
        name: 'connection',
        label: 'Conexión',
        type: ControlArgumentType.string,
        required: true,
      ),
    ],
  );

  @override
  String get module => 'wifi';

  @override
  String get action => 'forget';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// The deletion runs to completion and does not support cancellation.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final connectionResult = context.arguments.string('connection');
    if (connectionResult is Failure<String>) {
      return Failure(connectionResult.error);
    }
    final connection = (connectionResult as Success<String>).value;

    try {
      final output = await _useCase.execute(
        ForgetWifiNetworkInput(connectionName: connection),
      );
      return switch (output) {
        ForgetWifiNetworkSuccess() => Success({
          'forgotten': true,
          'connection': connection,
        }),
        ForgetWifiNetworkFailed(:final error) => Failure(error),
      };
    } catch (error) {
      return Failure(
        CouldNotExecute('wifi_forget_failed', details: '${error.runtimeType}'),
      );
    }
  }
}
