import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/i_ping_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';
import 'package:dry_devil/modules/sharing/services/peer/i_peer_client_service.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

const String _codePeerNotFound = 'sharing_peer_not_found';

/// `IPingPeerUseCase` implementation.
///
/// Resuelve el peer en la libreta, consulta `/v1/health` y guarda
/// `lastSeenAt`; si la etiqueta local estaba vacía la completa con la que
/// anuncia el peer. El token nunca sale de este caso de uso.
final class PingPeerUseCase implements IPingPeerUseCase {
  PingPeerUseCase({
    required ISharingPeersRepository repository,
    required IPeerClientService client,
  }) : _repository = repository,
       _client = client;

  final ISharingPeersRepository _repository;
  final IPeerClientService _client;

  @override
  Future<PingPeerOutput> execute(PingPeerInput input) async {
    final loaded = await _repository.findAll(const FindAllPeersQuery());
    if (loaded is Failure<List<SharingPeer>>) {
      return PingPeerFailed(loaded.error);
    }
    final peer = _findPeer(
      (loaded as Success<List<SharingPeer>>).value,
      input.peerId,
    );
    if (peer == null) {
      return const PingPeerFailed(NotFound(_codePeerNotFound));
    }

    final pinged = await _client.ping(peer);
    if (pinged is Failure<PeerInfo>) {
      return PingPeerFailed(pinged.error);
    }
    final info = (pinged as Success<PeerInfo>).value;

    final hasLabel = peer.deviceLabel.trim().isNotEmpty;
    final saved = await _repository.save(
      SavePeerCommand(
        peer: _touch(peer, deviceLabel: hasLabel ? null : info.deviceLabel),
      ),
    );
    if (saved is Failure<bool>) {
      return PingPeerFailed(saved.error);
    }
    return PingPeerSuccess(info);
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

/// Copia el peer con `lastSeenAt` en el instante actual.
SharingPeer _touch(SharingPeer peer, {String? deviceLabel}) {
  return SharingPeer(
    id: peer.id,
    deviceId: peer.deviceId,
    deviceLabel: deviceLabel ?? peer.deviceLabel,
    hostname: peer.hostname,
    address: peer.address,
    port: peer.port,
    token: peer.token,
    transport: peer.transport,
    tls: peer.tls,
    protocolVersion: peer.protocolVersion,
    pairedAt: peer.pairedAt,
    lastSeenAt: DateTime.now().toUtc(),
    trusted: peer.trusted,
  );
}
