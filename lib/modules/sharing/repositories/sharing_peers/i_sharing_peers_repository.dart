import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';

/// Contrato de persistencia de la libreta de peers de intercambio.
///
/// Nunca conecta ni descubre peers: solo guarda, borra y lee los equipos que el
/// operador ya eligió.
abstract interface class ISharingPeersRepository {
  Future<Result<bool>> save(SavePeerCommand command);

  Future<Result<bool>> delete(DeletePeerCommand command);

  Future<Result<List<SharingPeer>>> findAll(FindAllPeersQuery query);
}
