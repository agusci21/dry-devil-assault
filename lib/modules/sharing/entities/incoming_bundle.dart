import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';

/// Oferta de paquete recibida por HTTP o Bluetooth, antes de importar.
enum IncomingBundleStatus { offered, accepted, rejected, failed }

/// Oferta efímera de un peer.
///
/// No se persiste en Hive: se muestra en la pantalla de recepción, el operador
/// la acepta o rechaza, y el resultado queda en `sharing_bundles`. El manifest
/// ya viajó en la oferta para que el operador vea qué contiene antes de
/// importar.
final class IncomingBundle extends Equatable {
  const IncomingBundle({
    required this.bundleId,
    required this.peerId,
    required this.manifest,
    required this.receivedAt,
    this.deviceLabel = '',
    this.sizeBytes = 0,
    this.status = IncomingBundleStatus.offered,
    this.error,
  });

  final String bundleId;
  final String peerId;
  final String deviceLabel;
  final SharingManifest manifest;
  final int sizeBytes;
  final DateTime receivedAt;
  final IncomingBundleStatus status;
  final String? error;

  String get displayLabel {
    final label = deviceLabel.trim();
    if (label.isNotEmpty) return label;
    return manifest.origin.displayLabel;
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': 1,
      'bundleId': bundleId,
      'peerId': peerId,
      'deviceLabel': deviceLabel,
      'manifest': manifest.toMap(),
      'sizeBytes': sizeBytes,
      'receivedAt': sharingDateString(receivedAt),
      'status': status.name,
      if (error != null) 'error': error,
    };
  }

  static IncomingBundle? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final bundleId = sharingString(map['bundleId']);
    final peerId = sharingString(map['peerId']);
    final manifest = SharingManifest.fromMap(map['manifest']);
    final receivedAt = sharingDate(map['receivedAt']);
    if (bundleId == null ||
        peerId == null ||
        manifest == null ||
        receivedAt == null) {
      return null;
    }
    return IncomingBundle(
      bundleId: bundleId,
      peerId: peerId,
      deviceLabel: sharingString(map['deviceLabel']) ?? '',
      manifest: manifest,
      sizeBytes: sharingInt(map['sizeBytes']) ?? 0,
      receivedAt: receivedAt,
      status: _status(map['status']),
      error: sharingString(map['error']),
    );
  }

  @override
  List<Object?> get props => [
    bundleId,
    peerId,
    deviceLabel,
    manifest,
    sizeBytes,
    receivedAt,
    status,
    error,
  ];
}

IncomingBundleStatus _status(Object? raw) {
  final name = sharingName(raw);
  for (final value in IncomingBundleStatus.values) {
    if (sharingName(value.name) == name) return value;
  }
  return IncomingBundleStatus.offered;
}
