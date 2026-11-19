import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';

/// Documento de la caja `sharing_results`.
///
/// Representa una contraseña recuperada, propia o importada. La clave es
/// [hashKey], por lo que el mismo hash recuperado en dos equipos se muestra
/// una sola vez. [ssid] y [bssid] son metadatos opcionales para la UI y no
/// viajan en `results.json`.
final class CrackedNetwork extends Equatable {
  const CrackedNetwork({
    required this.hashKey,
    required this.rawHash,
    required this.password,
    required this.crackedAt,
    required this.sourceDeviceId,
    this.sourceJobId,
    this.ssid,
    this.bssid,
  });

  final String hashKey;
  final String rawHash;
  final String password;
  final DateTime crackedAt;
  final String sourceDeviceId;
  final String? sourceJobId;
  final String? ssid;
  final String? bssid;

  String get id => hashKey;

  /// Contraseña enmascarada para listados; el valor en claro se revela bajo
  /// demanda.
  String get maskedPassword {
    if (password.isEmpty) return '';
    if (password.length <= 4) return '•' * password.length;
    const visible = 2;
    return '${password.substring(0, visible)}'
        '${'•' * (password.length - visible * 2)}'
        '${password.substring(password.length - visible)}';
  }

  SharingResultEntry toResultEntry() {
    return SharingResultEntry(
      hashKey: hashKey,
      rawHash: rawHash,
      password: password,
      crackedAt: crackedAt,
      sourceDeviceId: sourceDeviceId,
      sourceJobId: sourceJobId,
    );
  }

  static CrackedNetwork fromResultEntry(
    SharingResultEntry entry, {
    String? ssid,
    String? bssid,
  }) {
    return CrackedNetwork(
      hashKey: entry.hashKey,
      rawHash: entry.rawHash,
      password: entry.password,
      crackedAt: entry.crackedAt,
      sourceDeviceId: entry.sourceDeviceId,
      sourceJobId: entry.sourceJobId,
      ssid: ssid,
      bssid: bssid,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': 1,
      'hashKey': hashKey,
      'rawHash': rawHash,
      'password': password,
      'crackedAt': sharingDateString(crackedAt),
      'sourceDeviceId': sourceDeviceId,
      if (sourceJobId != null) 'sourceJobId': sourceJobId,
      if (ssid != null) 'ssid': ssid,
      if (bssid != null) 'bssid': bssid,
    };
  }

  static CrackedNetwork? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final hashKey = sharingString(map['hashKey']);
    final rawHash = sharingString(map['rawHash']);
    if (hashKey == null || rawHash == null) return null;
    return CrackedNetwork(
      hashKey: hashKey,
      rawHash: rawHash,
      password: map['password']?.toString() ?? '',
      crackedAt: sharingDateOrEpoch(map['crackedAt']),
      sourceDeviceId: sharingString(map['sourceDeviceId']) ?? '',
      sourceJobId: sharingString(map['sourceJobId']),
      ssid: sharingString(map['ssid']),
      bssid: sharingString(map['bssid']),
    );
  }

  @override
  List<Object?> get props => [
    hashKey,
    rawHash,
    password,
    crackedAt,
    sourceDeviceId,
    sourceJobId,
    ssid,
    bssid,
  ];
}
