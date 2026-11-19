import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/i_remove_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';

const String _codePeerNotFound = 'sharing_peer_not_found';

/// `IRemovePeerUseCase` implementation.
///
/// El repositorio borra de forma idempotente; el caso de uso decide si el peer
/// existía para distinguir un olvido real de un id desconocido.
final class RemovePeerUseCase implements IRemovePeerUseCase {
  RemovePeerUseCase({required ISharingPeersRepository repository})
    : _repository = repository;

  final ISharingPeersRepository _repository;

  @override
  Future<RemovePeerOutput> execute(RemovePeerInput input) async {
    final peerId = input.peerId.trim();
    final loaded = await _repository.findAll(const FindAllPeersQuery());
    if (loaded is Failure<List<SharingPeer>>) {
      return RemovePeerFailed(loaded.error);
    }
    final peers = (loaded as Success<List<SharingPeer>>).value;
    var exists = false;
    for (final peer in peers) {
      if (peer.id == peerId) {
        exists = true;
        break;
      }
    }
    if (!exists) {
      return const RemovePeerFailed(NotFound(_codePeerNotFound));
    }

    final deleted = await _repository.delete(DeletePeerCommand(peerId: peerId));
    if (deleted is Failure<bool>) {
      return RemovePeerFailed(deleted.error);
    }
    return RemovePeerSuccess(peerId);
  }
}
