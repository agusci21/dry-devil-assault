import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/i_list_remote_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';
import 'package:dry_devil/modules/sharing/services/peer/i_peer_client_service.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

const String _codePeerNotFound = 'sharing_peer_not_found';

/// `IListRemoteBundlesUseCase` implementation.
///
/// Resuelve el peer en la libreta y delega el inventario en
/// `IPeerClientService.listArtifacts`; no descarga ni decide qué traer.
final class ListRemoteBundlesUseCase implements IListRemoteBundlesUseCase {
  ListRemoteBundlesUseCase({
    required ISharingPeersRepository repository,
    required IPeerClientService client,
  }) : _repository = repository,
       _client = client;

  final ISharingPeersRepository _repository;
  final IPeerClientService _client;

  @override
  Future<ListRemoteBundlesOutput> execute(ListRemoteBundlesInput input) async {
    final loaded = await _repository.findAll(const FindAllPeersQuery());
    if (loaded is Failure<List<SharingPeer>>) {
      return ListRemoteBundlesFailed(loaded.error);
    }
    final peer = _findPeer(
      (loaded as Success<List<SharingPeer>>).value,
      input.peerId,
    );
    if (peer == null) {
      return const ListRemoteBundlesFailed(NotFound(_codePeerNotFound));
    }

    final listed = await _client.listArtifacts(peer);
    if (listed is Failure<List<RemoteArtifact>>) {
      return ListRemoteBundlesFailed(listed.error);
    }
    return ListRemoteBundlesSuccess(
      (listed as Success<List<RemoteArtifact>>).value,
    );
  }
}

SharingPeer? _findPeer(List<SharingPeer> peers, String peerId) {
  final id = peerId.trim();
  if (id.isEmpty) return null;
  for (final peer in peers) {
    if (peer.id == id) return peer;
  }
  return null;
}
