import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';

/// Un paquete se exporta desde este equipo o se importa desde otro.
enum SharingBundleDirection { export, import }

/// Estado de preparación/importación del paquete en el equipo local.
enum SharingBundleStatus { pending, ready, failed }

/// Documento de la caja `sharing_bundles`.
///
/// Guarda el historial de paquetes `.ddshare` creados o importados. El archivo
/// binario no se embebe: solo su ruta y un resumen del manifest.
final class SharingBundle extends Equatable {
  const SharingBundle({
    required this.id,
    required this.bundleId,
    required this.createdAt,
    required this.direction,
    this.status = SharingBundleStatus.pending,
    this.peerId,
    this.peerLabel,
    this.path,
    this.sizeBytes = 0,
    this.captureCount = 0,
    this.entryCount = 0,
    this.resultCount = 0,
    this.manifest,
    this.importedAt,
    this.error,
  });

  /// Clave local del documento (puede coincidir con [bundleId] al exportar).
  final String id;
  final String bundleId;
  final DateTime createdAt;
  final SharingBundleDirection direction;
  final SharingBundleStatus status;

  /// Equipo remoto asociado (exportado hacia o importado desde).
  final String? peerId;
  final String? peerLabel;

  /// Ruta del `.ddshare` en disco; `null` si solo quedó el resumen.
  final String? path;
  final int sizeBytes;
  final int captureCount;
  final int entryCount;
  final int resultCount;
  final SharingManifest? manifest;
  final DateTime? importedAt;
  final String? error;

  bool get isExport => direction == SharingBundleDirection.export;

  bool get isReady => status == SharingBundleStatus.ready;

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': 1,
      'id': id,
      'bundleId': bundleId,
      'createdAt': sharingDateString(createdAt),
      'direction': direction.name,
      'status': status.name,
      if (peerId != null) 'peerId': peerId,
      if (peerLabel != null) 'peerLabel': peerLabel,
      if (path != null) 'path': path,
      'sizeBytes': sizeBytes,
      'captureCount': captureCount,
      'entryCount': entryCount,
      'resultCount': resultCount,
      if (manifest != null) 'manifest': manifest!.toMap(),
      if (importedAt != null) 'importedAt': sharingDateString(importedAt),
      if (error != null) 'error': error,
    };
  }

  static SharingBundle? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final id = sharingString(map['id']) ?? sharingString(map['bundleId']);
    final bundleId = sharingString(map['bundleId']);
    final createdAt = sharingDate(map['createdAt']);
    final direction = _direction(map['direction']);
    if (id == null ||
        bundleId == null ||
        createdAt == null ||
        direction == null) {
      return null;
    }
    return SharingBundle(
      id: id,
      bundleId: bundleId,
      createdAt: createdAt,
      direction: direction,
      status: _status(map['status']),
      peerId: sharingString(map['peerId']),
      peerLabel: sharingString(map['peerLabel']),
      path: sharingString(map['path']),
      sizeBytes: sharingInt(map['sizeBytes']) ?? 0,
      captureCount: sharingInt(map['captureCount']) ?? 0,
      entryCount: sharingInt(map['entryCount']) ?? 0,
      resultCount: sharingInt(map['resultCount']) ?? 0,
      manifest: SharingManifest.fromMap(map['manifest']),
      importedAt: sharingDate(map['importedAt']),
      error: sharingString(map['error']),
    );
  }

  @override
  List<Object?> get props => [
    id,
    bundleId,
    createdAt,
    direction,
    status,
    peerId,
    peerLabel,
    path,
    sizeBytes,
    captureCount,
    entryCount,
    resultCount,
    manifest,
    importedAt,
    error,
  ];
}

SharingBundleDirection? _direction(Object? raw) {
  final name = sharingName(raw);
  for (final value in SharingBundleDirection.values) {
    if (sharingName(value.name) == name) return value;
  }
  return null;
}

SharingBundleStatus _status(Object? raw) {
  final name = sharingName(raw);
  for (final value in SharingBundleStatus.values) {
    if (sharingName(value.name) == name) return value;
  }
  return SharingBundleStatus.pending;
}
