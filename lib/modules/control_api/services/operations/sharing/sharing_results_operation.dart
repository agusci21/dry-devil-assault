import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/i_list_cracked_networks_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_output.dart';

/// `sharing.results`: contraseñas recuperadas, propias e importadas.
///
/// Es un listado: la contraseña viaja enmascarada (`maskedPassword`) y el
/// valor en claro solo se revela por una acción explícita del operador. El
/// límite lo valida `ControlArguments` (`1..200`).
final class SharingResultsOperation implements IControlOperation {
  const SharingResultsOperation(this._useCase);

  final IListCrackedNetworksUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'results',
    label: 'Redes descifradas',
    arguments: [
      ControlArgumentSchema(
        name: 'limit',
        label: 'Cantidad',
        type: ControlArgumentType.integer,
        defaultValue: 50,
        min: 1,
        max: 200,
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'results';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Un listado no tiene efectos ni se puede cancelar.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final limitResult = context.arguments.integer(
      'limit',
      fallback: 50,
      min: 1,
      max: 200,
    );
    if (limitResult is Failure<int>) return Failure(limitResult.error);
    final limit = (limitResult as Success<int>).value;

    final output = await _useCase.execute(
      ListCrackedNetworksInput(limit: limit),
    );
    return switch (output) {
      ListCrackedNetworksSuccess(:final networks) => Success({
        'results': [
          for (final network in networks)
            {
              'schemaVersion': 1,
              'hashKey': network.hashKey,
              'rawHash': network.rawHash,
              'maskedPassword': network.maskedPassword,
              'crackedAt': network.crackedAt.toUtc().toIso8601String(),
              'sourceDeviceId': network.sourceDeviceId,
              if (network.sourceJobId != null)
                'sourceJobId': network.sourceJobId,
              if (network.ssid != null) 'ssid': network.ssid,
              if (network.bssid != null) 'bssid': network.bssid,
            },
        ],
      }),
      ListCrackedNetworksFailed(:final error) => Failure(error),
    };
  }
}
