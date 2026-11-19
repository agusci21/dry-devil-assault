import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/i_send_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/i_sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';
import 'package:dry_devil/modules/sharing/services/peer/i_peer_client_service.dart';

const String _codePeerNotFound = 'sharing_peer_not_found';
const String _codeBundleNotFound = 'sharing_bundle_not_found';
const String _codeBundleMissing = 'sharing_bundle_missing';

/// `ISendBundleUseCase` implementation.
///
/// Resuelve peer y paquete, comprueba que el `.ddshare` sigue en disco y delega
/// la subida en `IPeerClientService`. Sin `dart:io`: las rutas se consultan por
/// `ISharingFiles` y el nombre se deriva del propio path.
final class SendBundleUseCase implements ISendBundleUseCase {
  SendBundleUseCase({
    required ISharingPeersRepository peers,
    required ISharingBundlesRepository bundles,
    required IPeerClientService client,
    required ISharingFiles files,
  }) : _peers = peers,
       _bundles = bundles,
       _client = client,
       _files = files;

  final ISharingPeersRepository _peers;
  final ISharingBundlesRepository _bundles;
  final IPeerClientService _client;
  final ISharingFiles _files;

  @override
  Future<SendBundleOutput> execute(SendBundleInput input) async {
    final loadedPeers = await _peers.findAll(const FindAllPeersQuery());
    if (loadedPeers is Failure<List<SharingPeer>>) {
      return SendBundleFailed(loadedPeers.error);
    }
    final peer = _findPeer(
      (loadedPeers as Success<List<SharingPeer>>).value,
      input.peerId,
    );
    if (peer == null) {
      return const SendBundleFailed(NotFound(_codePeerNotFound));
    }

    final bundleId = input.bundleId.trim();
    if (bundleId.isEmpty) {
      return const SendBundleFailed(NotFound(_codeBundleNotFound));
    }
    final loadedBundle = await _bundles.findOne(
      FindBundleQuery(bundleId: bundleId),
    );
    if (loadedBundle is Failure<SharingBundle?>) {
      return SendBundleFailed(loadedBundle.error);
    }
    final bundle = (loadedBundle as Success<SharingBundle?>).value;
    if (bundle == null) {
      return const SendBundleFailed(NotFound(_codeBundleNotFound));
    }

    final path = bundle.path?.trim() ?? '';
    if (path.isEmpty || !await _files.exists(path)) {
      return const SendBundleFailed(NotFound(_codeBundleMissing));
    }

    final uploaded = await _client.upload(peer, path, name: _baseName(path));
    if (uploaded is Failure<ArtifactDescriptor>) {
      return SendBundleFailed(uploaded.error);
    }

    final saved = await _peers.save(SavePeerCommand(peer: _touch(peer)));
    if (saved is Failure<bool>) {
      return SendBundleFailed(saved.error);
    }
    return SendBundleSuccess((uploaded as Success<ArtifactDescriptor>).value);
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

/// Último segmento no vacío del path, sin depender de `dart:io`/`package:path`.
String _baseName(String path) {
  final parts = path.trim().split(RegExp(r'[/\\]'));
  for (var index = parts.length - 1; index >= 0; index--) {
    final part = parts[index].trim();
    if (part.isNotEmpty) return part;
  }
  return path.trim();
}

/// Copia el peer con `lastSeenAt` en el instante actual.
SharingPeer _touch(SharingPeer peer) {
  return SharingPeer(
    id: peer.id,
    deviceId: peer.deviceId,
    deviceLabel: peer.deviceLabel,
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
