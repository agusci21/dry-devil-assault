import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/i_list_peers_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';

/// `IListPeersUseCase` implementation.
final class ListPeersUseCase implements IListPeersUseCase {
  ListPeersUseCase({required ISharingPeersRepository repository})
    : _repository = repository;

  final ISharingPeersRepository _repository;

  @override
  Future<ListPeersOutput> execute(ListPeersInput input) async {
    final result = await _repository.findAll(const FindAllPeersQuery());
    if (result is Failure<List<SharingPeer>>) {
      return ListPeersFailed(result.error);
    }
    return ListPeersSuccess((result as Success<List<SharingPeer>>).value);
  }
}
