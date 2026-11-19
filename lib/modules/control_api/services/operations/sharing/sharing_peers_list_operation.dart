import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/i_list_peers_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';

/// `sharing.peers.list`: libreta de equipos recordados, sin secretos.
///
/// El token del peer nunca se publica: el catálogo remoto solo necesita la
/// identidad y el alcance del último contacto para elegir un destino.
final class SharingPeersListOperation implements IControlOperation {
  const SharingPeersListOperation(this._useCase);

  final IListPeersUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'peers.list',
    label: 'Equipos recordados',
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'peers.list';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Un listado no tiene efectos ni se puede cancelar.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final output = await _useCase.execute(const ListPeersInput());
    return switch (output) {
      ListPeersSuccess(:final peers) => Success({
        'peers': [
          for (final peer in peers)
            {
              'id': peer.id,
              'deviceId': peer.deviceId,
              'deviceLabel': peer.deviceLabel,
              'hostname': peer.hostname,
              'address': peer.address,
              'port': peer.port,
              'transport': peer.transport.name,
              'tls': peer.tls,
              'lastSeenAt': sharingDateString(peer.lastSeenAt),
            },
        ],
      }),
      ListPeersFailed(:final error) => Failure(error),
    };
  }
}
