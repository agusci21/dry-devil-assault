import 'package:equatable/equatable.dart';

/// Paquete `.ddshare` anunciado por `GET /v1/artifacts` de un peer.
///
/// No expone rutas absolutas ni secretos: solo lo necesario para decidir una
/// descarga.
final class RemoteArtifact extends Equatable {
  const RemoteArtifact({
    required this.id,
    required this.name,
    required this.size,
    required this.sha256,
    required this.createdAt,
  });

  final String id;
  final String name;
  final int size;

  /// SHA-256 hex en minúsculas del `.ddshare` completo.
  final String sha256;
  final DateTime createdAt;

  @override
  List<Object?> get props => [id, name, size, sha256, createdAt];
}

/// Identidad y versión que anuncia el peer en `GET /v1/health`.
final class PeerInfo extends Equatable {
  const PeerInfo({
    required this.deviceLabel,
    required this.hostname,
    required this.version,
    required this.protocolVersion,
    this.modules,
  });

  final String deviceLabel;
  final String hostname;
  final String version;
  final int protocolVersion;
  final List<String>? modules;

  @override
  List<Object?> get props => [
    deviceLabel,
    hostname,
    version,
    protocolVersion,
    modules,
  ];
}
