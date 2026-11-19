import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/i_list_remote_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';

/// `sharing.peers.bundles`: paquetes que anuncia un equipo de la libreta.
///
/// La descarga del inventario queda en `IListRemoteBundlesUseCase`; la
/// operación solo publica el descriptor de cada paquete, sin rutas absolutas.
final class SharingPeersBundlesOperation implements IControlOperation {
  const SharingPeersBundlesOperation(this._useCase);

  final IListRemoteBundlesUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'peers.bundles',
    label: 'Paquetes del equipo',
    arguments: [
      ControlArgumentSchema(
        name: 'peerId',
        label: 'Equipo',
        type: ControlArgumentType.string,
        required: true,
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'peers.bundles';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Un listado no tiene efectos ni se puede cancelar.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final peerIdResult = context.arguments.string('peerId');
    if (peerIdResult is Failure<String>) return Failure(peerIdResult.error);

    final output = await _useCase.execute(
      ListRemoteBundlesInput(peerId: (peerIdResult as Success<String>).value),
    );
    return switch (output) {
      ListRemoteBundlesSuccess(:final artifacts) => Success({
        'artifacts': [
          for (final artifact in artifacts)
            {
              'id': artifact.id,
              'name': artifact.name,
              'size': artifact.size,
              'sha256': artifact.sha256,
              'createdAt': sharingDateString(artifact.createdAt),
            },
        ],
      }),
      ListRemoteBundlesFailed(:final error) => Failure(error),
    };
  }
}
