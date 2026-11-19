import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';

/// Tamaño de chunk del carril de artefactos (32 KiB).
///
/// El cliente lo usa tanto para `artifact.get` como para `artifact.put.chunk`;
/// en base64 una línea ronda los 44 KiB, por debajo del límite de 64 KiB.
const int artifactChunkSize = 32 * 1024;

/// Tamaño máximo de un paquete `.ddshare` transferido por el carril.
const int artifactMaxBytes = 64 * 1024 * 1024;

/// Paquete `.ddshare` visible para `artifact.list` y `artifact.get`.
///
/// No expone rutas absolutas, tokens, contraseñas ni passphrases: solo el
/// inventario necesario para que el peer decida si descarga el paquete.
final class ArtifactDescriptor extends Equatable {
  const ArtifactDescriptor({
    required this.id,
    required this.name,
    required this.size,
    required this.sha256,
    required this.createdAt,
    required this.direction,
  });

  /// Identificador local opaco; se resuelve contra el inventario, nunca se
  /// concatena a una ruta.
  final String id;

  /// Nombre del archivo (solo el último segmento, ya saneado).
  final String name;

  final int size;

  /// SHA-256 hex en minúsculas del `.ddshare` completo.
  final String sha256;

  final DateTime createdAt;

  /// `export` para paquetes listos para enviar, `import` para los recibidos.
  final SharingBundleDirection direction;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'size': size,
      'sha256': sha256,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'direction': direction.name,
    };
  }

  @override
  List<Object?> get props => [id, name, size, sha256, createdAt, direction];
}

/// Transferencia de descarga abierta por `openDownload`.
final class DownloadHandle {
  const DownloadHandle({
    required this.transferId,
    required this.descriptor,
    required this.totalChunks,
  });

  final String transferId;
  final ArtifactDescriptor descriptor;

  /// `ceil(size / artifactChunkSize)`.
  final int totalChunks;
}

/// Transferencia de subida abierta por `beginUpload`.
final class UploadHandle {
  const UploadHandle({required this.transferId, required this.artifactId});

  final String transferId;

  /// Id local que tendrá el paquete recibido al registrarse en el historial.
  final String artifactId;
}
