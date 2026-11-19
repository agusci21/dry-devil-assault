import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/i_remove_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_output.dart';

/// `sharing.peers.remove`: olvida un equipo de la libreta.
///
/// Un id desconocido es `NotFound` del caso de uso; la operación lo propaga.
final class SharingPeersRemoveOperation implements IControlOperation {
  const SharingPeersRemoveOperation(this._useCase);

  final IRemovePeerUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'peers.remove',
    label: 'Olvidar equipo',
    arguments: [
      ControlArgumentSchema(
        name: 'id',
        label: 'Equipo',
        type: ControlArgumentType.string,
        required: true,
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'peers.remove';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Borrar la libreta no se puede cancelar.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final idResult = context.arguments.string('id');
    if (idResult is Failure<String>) return Failure(idResult.error);

    final output = await _useCase.execute(
      RemovePeerInput(peerId: (idResult as Success<String>).value),
    );
    return switch (output) {
      RemovePeerSuccess() => const Success({'removed': true}),
      RemovePeerFailed(:final error) => Failure(error),
    };
  }
}
