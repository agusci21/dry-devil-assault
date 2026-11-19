import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';

/// Qué tipo de artefacto del paquete representa una importación.
///
/// La captura y el job de un mismo paquete pueden compartir `sourceRecordId`;
/// el tipo forma parte de la clave de idempotencia.
enum ImportedKind { capture, job }

/// Documento de la caja `sharing_imports`.
///
/// Mapea un id del paquete (origen) a un id local. Es la única fuente para la
/// idempotencia: reimportar el mismo `bundleId` no duplica capturas ni jobs.
final class ImportedRef extends Equatable {
  const ImportedRef({
    required this.bundleId,
    required this.sourceDeviceId,
    required this.sourceRecordId,
    required this.localRecordId,
    this.kind = ImportedKind.capture,
    this.sourceJobId,
    this.localJobId,
    this.importedAt,
  });

  final String bundleId;
  final ImportedKind kind;
  final String sourceDeviceId;
  final String sourceRecordId;
  final String localRecordId;
  final String? sourceJobId;
  final String? localJobId;
  final DateTime? importedAt;

  /// Clave de la caja: un paquete puede traer varias capturas y jobs.
  String get id => '$bundleId:${kind.name}:$sourceRecordId';

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': 1,
      'id': id,
      'bundleId': bundleId,
      'kind': kind.name,
      'sourceDeviceId': sourceDeviceId,
      'sourceRecordId': sourceRecordId,
      'localRecordId': localRecordId,
      if (sourceJobId != null) 'sourceJobId': sourceJobId,
      if (localJobId != null) 'localJobId': localJobId,
      if (importedAt != null) 'importedAt': sharingDateString(importedAt),
    };
  }

  static ImportedRef? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final bundleId = sharingString(map['bundleId']);
    final sourceRecordId = sharingString(map['sourceRecordId']);
    final localRecordId = sharingString(map['localRecordId']);
    if (bundleId == null || sourceRecordId == null || localRecordId == null) {
      return null;
    }
    return ImportedRef(
      bundleId: bundleId,
      kind: _kind(map['kind']),
      sourceDeviceId: sharingString(map['sourceDeviceId']) ?? '',
      sourceRecordId: sourceRecordId,
      localRecordId: localRecordId,
      sourceJobId: sharingString(map['sourceJobId']),
      localJobId: sharingString(map['localJobId']),
      importedAt: sharingDate(map['importedAt']),
    );
  }

  @override
  List<Object?> get props => [
    id,
    bundleId,
    kind,
    sourceDeviceId,
    sourceRecordId,
    localRecordId,
    sourceJobId,
    localJobId,
    importedAt,
  ];
}

/// Resuelve el tipo persistido; un documento anterior a `kind` es una captura.
ImportedKind _kind(Object? raw) {
  final name = sharingName(raw);
  for (final kind in ImportedKind.values) {
    if (sharingName(kind.name) == name) return kind;
  }
  return ImportedKind.capture;
}
