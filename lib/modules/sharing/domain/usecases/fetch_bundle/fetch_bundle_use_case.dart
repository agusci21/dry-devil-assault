import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/i_fetch_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_output.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/i_import_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';
import 'package:dry_devil/modules/sharing/services/peer/i_peer_client_service.dart';

const String _codePeerNotFound = 'sharing_peer_not_found';
const String _codeTransferFailed = 'sharing_transfer_failed';

/// `IFetchBundleUseCase` implementation.
///
/// Descarga el artefacto elegido en el directorio `incoming`, lo importa con
/// `IImportBundleUseCase` cuando [FetchBundleInput.importAfter] está activo y
/// refresca `lastSeenAt` del peer. Un fallo de importación preserva el
/// `AppError` original.
final class FetchBundleUseCase implements IFetchBundleUseCase {
  FetchBundleUseCase({
    required ISharingPeersRepository peers,
    required IPeerClientService client,
    required ISharingFiles files,
    required IImportBundleUseCase imports,
  }) : _peers = peers,
       _client = client,
       _files = files,
       _imports = imports;

  final ISharingPeersRepository _peers;
  final IPeerClientService _client;
  final ISharingFiles _files;
  final IImportBundleUseCase _imports;

  @override
  Future<FetchBundleOutput> execute(FetchBundleInput input) async {
    final loaded = await _peers.findAll(const FindAllPeersQuery());
    if (loaded is Failure<List<SharingPeer>>) {
      return FetchBundleFailed(loaded.error);
    }
    final peer = _findPeer(
      (loaded as Success<List<SharingPeer>>).value,
      input.peerId,
    );
    if (peer == null) {
      return const FetchBundleFailed(NotFound(_codePeerNotFound));
    }

    final remoteId = input.remoteId.trim();
    final String destination;
    try {
      await _files.prepare();
      destination = await _uniqueIncomingPath('$remoteId.ddshare');
    } catch (error) {
      return FetchBundleFailed(
        CouldNotExecute(_codeTransferFailed, details: '$error'),
      );
    }

    final downloaded = await _client.download(
      peer,
      remoteId,
      destPath: destination,
    );
    if (downloaded is Failure<ArtifactDescriptor>) {
      return FetchBundleFailed(downloaded.error);
    }

    ImportBundleSuccess? imported;
    if (input.importAfter) {
      final result = await _imports.execute(
        ImportBundleInput(path: destination, passphrase: input.passphrase),
      );
      if (result is ImportBundleFailed) {
        return FetchBundleFailed(result.error);
      }
      imported = result as ImportBundleSuccess;
    }

    final saved = await _peers.save(SavePeerCommand(peer: _touch(peer)));
    if (saved is Failure<bool>) {
      return FetchBundleFailed(saved.error);
    }
    return FetchBundleSuccess(downloadedPath: destination, imported: imported);
  }

  /// Ruta única dentro de `incoming/` para no pisar un paquete ya descargado.
  ///
  /// Un mismo `remoteId` puede descargarse varias veces; el paquete anterior
  /// se conserva y el nuevo recibe un sufijo. `PeerClientService` sigue
  /// rechazando una colisión para no sobrescribir nunca.
  Future<String> _uniqueIncomingPath(String fileName) async {
    var candidate = _files.incomingPath(fileName);
    if (!await _files.exists(candidate)) return candidate;

    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    final ext = dot > 0 ? fileName.substring(dot) : '';
    for (var attempt = 0; attempt < 32; attempt++) {
      candidate = _files.incomingPath(
        '${stem}_${DateTime.now().microsecondsSinceEpoch}_$attempt$ext',
      );
      if (!await _files.exists(candidate)) return candidate;
    }
    throw const FormatException('incoming name exhausted');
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
