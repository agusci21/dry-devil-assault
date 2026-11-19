import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_sharing_peers_store.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';

/// `ISharingPeersRepository` sobre [ISharingPeersStore].
///
/// Los documentos corruptos se ignoran y se cuentan; la libreta nunca se cae
/// por un peer inválido. No se escriben tokens ni direcciones en los logs.
final class SharingPeersRepository implements ISharingPeersRepository {
  SharingPeersRepository({
    required ISharingPeersStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  final ISharingPeersStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<bool>> save(SavePeerCommand command) async {
    try {
      final peer = command.peer;
      await _store.write(peer.id, peer.toMap());
      _logger.info(
        'sharing.peer_saved',
        'Peer de intercambio guardado.',
        data: <String, Object?>{
          'id': peer.id,
          'deviceId': peer.deviceId,
          'transport': peer.transport.name,
        },
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'sharing.peer_save_failed',
        CouldNotExecute('sharing_peer_save_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<bool>> delete(DeletePeerCommand command) async {
    try {
      await _store.delete(command.peerId);
      _logger.info(
        'sharing.peer_deleted',
        'Peer de intercambio eliminado.',
        data: <String, Object?>{'id': command.peerId},
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'sharing.peer_delete_failed',
        CouldNotExecute('sharing_peer_delete_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<SharingPeer>>> findAll(FindAllPeersQuery query) async {
    try {
      final documents = await _store.readAll();
      final peers = <SharingPeer>[];
      var corrupt = 0;
      for (final document in documents) {
        final peer = SharingPeer.fromMap(document);
        if (peer == null) {
          corrupt++;
          continue;
        }
        peers.add(peer);
      }
      if (corrupt > 0) {
        _logger.warning(
          'sharing.peer_corrupt_ignored',
          'Documentos de peers corruptos ignorados.',
          data: <String, Object?>{'corrupt': corrupt},
        );
      }
      peers.sort(_comparePeers);
      return Success(peers);
    } catch (error) {
      return _failure(
        'sharing.peers_load_failed',
        CouldNotExecute('sharing_peers_load_failed', details: '$error'),
      );
    }
  }

  /// Los equipos vistos más recientemente primero; el resto por etiqueta.
  int _comparePeers(SharingPeer a, SharingPeer b) {
    final aSeen = a.lastSeenAt;
    final bSeen = b.lastSeenAt;
    if (aSeen != null && bSeen != null) {
      final bySeen = bSeen.compareTo(aSeen);
      if (bySeen != 0) return bySeen;
    } else if (aSeen != null) {
      return -1;
    } else if (bSeen != null) {
      return 1;
    }
    final byLabel = a.displayLabel.toLowerCase().compareTo(
      b.displayLabel.toLowerCase(),
    );
    return byLabel != 0 ? byLabel : a.id.compareTo(b.id);
  }

  Failure<T> _failure<T>(String event, AppError error) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code},
    );
    return Failure<T>(error);
  }
}
