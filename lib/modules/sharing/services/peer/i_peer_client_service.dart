import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

/// Cliente del listener HTTP/WS de otro Dry Devil.
///
/// Es un adaptador de transporte: no decide qué transferir ni cuándo. El caso
/// de uso elige el peer y el artefacto; este servicio solo habla HTTP con la
/// autenticación y los límites del protocolo.
///
/// Fallos tipados (todos `AppError`): `sharing_peer_token_required`,
/// `sharing_peer_invalid_endpoint`, `sharing_peer_unauthorized`,
/// `sharing_peer_busy`, `sharing_peer_unreachable`, `sharing_bundle_too_large`,
/// `sharing_bundle_corrupt` y `artifact_not_found`. Nunca se registra el token
/// ni el contenido transferido.
abstract interface class IPeerClientService {
  /// `GET /v1/health`: identidad y versión del peer.
  Future<Result<PeerInfo>> ping(SharingPeer peer);

  /// `GET /v1/artifacts`: inventario de paquetes del peer.
  Future<Result<List<RemoteArtifact>>> listArtifacts(SharingPeer peer);

  /// `HEAD` + `GET /v1/artifacts/<id>`: descarga, verifica y renombra a
  /// [destPath].
  Future<Result<ArtifactDescriptor>> download(
    SharingPeer peer,
    String artifactId, {
    required String destPath,
  });

  /// `POST /v1/artifacts?name=…`: sube el archivo local y devuelve el
  /// descriptor registrado por el peer.
  Future<Result<ArtifactDescriptor>> upload(
    SharingPeer peer,
    String filePath, {
    String? name,
  });
}
