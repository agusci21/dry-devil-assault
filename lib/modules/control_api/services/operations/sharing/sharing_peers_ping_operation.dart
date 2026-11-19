import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/i_ping_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_output.dart';

/// `sharing.peers.ping`: comprueba que un equipo de la libreta responde.
///
/// La conexión y el refresco de `lastSeenAt` quedan en `IPingPeerUseCase`; la
/// operación devuelve solo la identidad anunciada por el peer.
final class SharingPeersPingOperation implements IControlOperation {
  const SharingPeersPingOperation(this._useCase);

  final IPingPeerUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'peers.ping',
    label: 'Comprobar equipo',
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
  String get action => 'peers.ping';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// El sondeo se agota por el timeout del propio caso de uso.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final idResult = context.arguments.string('id');
    if (idResult is Failure<String>) return Failure(idResult.error);

    final output = await _useCase.execute(
      PingPeerInput(peerId: (idResult as Success<String>).value),
    );
    return switch (output) {
      PingPeerSuccess(:final info) => Success({
        'peer': {
          'deviceLabel': info.deviceLabel,
          'hostname': info.hostname,
          'version': info.version,
          'protocolVersion': info.protocolVersion,
          'modules': info.modules ?? const <String>[],
        },
      }),
      PingPeerFailed(:final error) => Failure(error),
    };
  }
}
