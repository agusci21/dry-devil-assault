import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';

/// Centinela para distinguir "no provisto" de `null` en [HandshakeRecord.copyWith].
const Object _unset = Object();

/// How a capture ended.
enum HandshakeOutcome { none, completed, failed, cancelled }

/// User-facing label for a capture outcome.
String handshakeOutcomeLabel(HandshakeOutcome outcome) => switch (outcome) {
  HandshakeOutcome.completed => 'Completada',
  HandshakeOutcome.failed => 'Falló',
  HandshakeOutcome.cancelled => 'Detenida',
  HandshakeOutcome.none => 'Sin estado',
};

/// Persisted metadata of a capture session.
///
/// The `.22000` hash file lives on disk; Hive only stores this small document,
/// keeping the box light on the 512 MB target.
final class HandshakeRecord extends Equatable {
  const HandshakeRecord({
    required this.id,
    required this.interfaceName,
    required this.outcome,
    required this.passive,
    required this.startedAt,
    required this.finishedAt,
    required this.duration,
    this.targetBssid,
    this.targetSsid,
    this.channel,
    this.exitCode,
    this.hashPath,
    this.capturePath,
    this.hashCount = 0,
    this.eapolCount = 0,
    this.pmkidCount = 0,
    this.accessPointCount = 0,
    this.clientCount = 0,
    this.networks = const [],
    this.error,
    this.originDeviceId,
    this.originDeviceLabel,
    this.originBundleId,
    this.importedAt,
  });

  /// Versión del documento Hive.
  ///
  /// v1 es el documento local original; v2 añade la procedencia opcional de una
  /// captura importada. Un documento v1 se sigue leyendo sin migración.
  static const int schemaVersion = 2;

  final String id;
  final String interfaceName;
  final HandshakeOutcome outcome;
  final bool passive;
  final DateTime startedAt;
  final DateTime finishedAt;
  final Duration duration;
  final String? targetBssid;
  final String? targetSsid;
  final int? channel;
  final int? exitCode;
  final String? hashPath;

  /// Raw dump kept when no `.22000` converter is available, when the capture
  /// was cancelled/failed, or when no hash could be built.
  final String? capturePath;
  final int hashCount;
  final int eapolCount;
  final int pmkidCount;
  final int accessPointCount;
  final int clientCount;
  final List<HandshakeNetwork> networks;
  final String? error;

  /// Procedencia opcional. En una captura propia los cuatro campos son `null`;
  /// una captura importada conserva estos metadatos sin cambiar su tipo ni su
  /// comportamiento en el historial.
  final String? originDeviceId;
  final String? originDeviceLabel;
  final String? originBundleId;
  final DateTime? importedAt;

  bool get hasHashes => hashCount > 0;

  /// Etiqueta corta de la procedencia, o `null` si la captura es local.
  String? get originLabel {
    final label = originDeviceLabel?.trim();
    if (label != null && label.isNotEmpty) return label;
    final device = originDeviceId?.trim();
    return device == null || device.isEmpty ? null : device;
  }

  String get targetLabel {
    if (targetSsid != null && targetSsid!.trim().isNotEmpty) {
      return targetSsid!;
    }
    if (targetBssid != null) return targetBssid!;
    return 'Todas las redes';
  }

  /// Copia el registro permitiendo limpiar campos opcionales con `null`.
  ///
  /// Los campos que admiten `null` usan un centinela: omitirlos conserva el
  /// valor actual y pasar `null` explícito lo borra. No cambia [toMap] ni
  /// [fromMap]; lo usa la exportación para reconstruir la captura importada.
  HandshakeRecord copyWith({
    String? id,
    String? interfaceName,
    HandshakeOutcome? outcome,
    bool? passive,
    DateTime? startedAt,
    DateTime? finishedAt,
    Duration? duration,
    Object? targetBssid = _unset,
    Object? targetSsid = _unset,
    Object? channel = _unset,
    Object? exitCode = _unset,
    Object? hashPath = _unset,
    Object? capturePath = _unset,
    int? hashCount,
    int? eapolCount,
    int? pmkidCount,
    int? accessPointCount,
    int? clientCount,
    List<HandshakeNetwork>? networks,
    Object? error = _unset,
    Object? originDeviceId = _unset,
    Object? originDeviceLabel = _unset,
    Object? originBundleId = _unset,
    Object? importedAt = _unset,
  }) {
    return HandshakeRecord(
      id: id ?? this.id,
      interfaceName: interfaceName ?? this.interfaceName,
      outcome: outcome ?? this.outcome,
      passive: passive ?? this.passive,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      duration: duration ?? this.duration,
      targetBssid: identical(targetBssid, _unset)
          ? this.targetBssid
          : targetBssid as String?,
      targetSsid: identical(targetSsid, _unset)
          ? this.targetSsid
          : targetSsid as String?,
      channel: identical(channel, _unset)
          ? this.channel
          : (channel as num?)?.toInt(),
      exitCode: identical(exitCode, _unset)
          ? this.exitCode
          : (exitCode as num?)?.toInt(),
      hashPath: identical(hashPath, _unset)
          ? this.hashPath
          : hashPath as String?,
      capturePath: identical(capturePath, _unset)
          ? this.capturePath
          : capturePath as String?,
      hashCount: hashCount ?? this.hashCount,
      eapolCount: eapolCount ?? this.eapolCount,
      pmkidCount: pmkidCount ?? this.pmkidCount,
      accessPointCount: accessPointCount ?? this.accessPointCount,
      clientCount: clientCount ?? this.clientCount,
      networks: networks ?? this.networks,
      error: identical(error, _unset) ? this.error : error as String?,
      originDeviceId: identical(originDeviceId, _unset)
          ? this.originDeviceId
          : originDeviceId as String?,
      originDeviceLabel: identical(originDeviceLabel, _unset)
          ? this.originDeviceLabel
          : originDeviceLabel as String?,
      originBundleId: identical(originBundleId, _unset)
          ? this.originBundleId
          : originBundleId as String?,
      importedAt: identical(importedAt, _unset)
          ? this.importedAt
          : importedAt as DateTime?,
    );
  }

  /// Hive document. Only small metadata and network summaries are stored; the
  /// `.22000` file stays on disk.
  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': schemaVersion,
      'id': id,
      'interfaceName': interfaceName,
      'outcome': outcome.name,
      'passive': passive,
      'startedAt': startedAt.toIso8601String(),
      'finishedAt': finishedAt.toIso8601String(),
      'durationMs': duration.inMilliseconds,
      'targetBssid': targetBssid,
      'targetSsid': targetSsid,
      'channel': channel,
      'exitCode': exitCode,
      'hashPath': hashPath,
      'capturePath': capturePath,
      'hashCount': hashCount,
      'eapolCount': eapolCount,
      'pmkidCount': pmkidCount,
      'accessPointCount': accessPointCount,
      'clientCount': clientCount,
      'networks': [
        for (final network in networks)
          {
            'bssid': network.bssid,
            'ssid': network.ssid,
            'eapolCount': network.eapolCount,
            'pmkidCount': network.pmkidCount,
          },
      ],
      'error': error,
      if (originDeviceId != null) 'originDeviceId': originDeviceId,
      if (originDeviceLabel != null) 'originDeviceLabel': originDeviceLabel,
      if (originBundleId != null) 'originBundleId': originBundleId,
      if (importedAt != null) 'importedAt': importedAt!.toIso8601String(),
    };
  }

  /// Reads a document written by [toMap]. Returns `null` when the required
  /// identity/timestamps are missing.
  static HandshakeRecord? fromMap(Object? raw) {
    final map = _asMap(raw);
    if (map == null) return null;
    final version = _int(map['schemaVersion']);
    if (version != null && version != 1 && version != schemaVersion) {
      return null;
    }
    final id = _string(map['id']);
    final interfaceName = _string(map['interfaceName']);
    final startedAt = _date(map['startedAt']);
    final finishedAt = _date(map['finishedAt']);
    if (id == null ||
        interfaceName == null ||
        startedAt == null ||
        finishedAt == null) {
      return null;
    }
    final networks = <HandshakeNetwork>[];
    for (final item in _asList(map['networks'])) {
      final itemMap = _asMap(item);
      if (itemMap == null) continue;
      final bssid = _string(itemMap['bssid']);
      if (bssid == null) continue;
      networks.add(
        HandshakeNetwork(
          bssid: bssid,
          ssid: _string(itemMap['ssid']) ?? '(red oculta)',
          eapolCount: _int(itemMap['eapolCount']) ?? 0,
          pmkidCount: _int(itemMap['pmkidCount']) ?? 0,
        ),
      );
    }
    return HandshakeRecord(
      id: id,
      interfaceName: interfaceName,
      outcome: _outcome(map['outcome']),
      passive: map['passive'] != false,
      startedAt: startedAt,
      finishedAt: finishedAt,
      duration: Duration(milliseconds: _int(map['durationMs']) ?? 0),
      targetBssid: _string(map['targetBssid']),
      targetSsid: _string(map['targetSsid']),
      channel: _int(map['channel']),
      exitCode: _int(map['exitCode']),
      hashPath: _string(map['hashPath']),
      capturePath: _string(map['capturePath']),
      hashCount: _int(map['hashCount']) ?? 0,
      eapolCount: _int(map['eapolCount']) ?? 0,
      pmkidCount: _int(map['pmkidCount']) ?? 0,
      accessPointCount: _int(map['accessPointCount']) ?? 0,
      clientCount: _int(map['clientCount']) ?? 0,
      networks: networks,
      error: _string(map['error']),
      originDeviceId: _string(map['originDeviceId']),
      originDeviceLabel: _string(map['originDeviceLabel']),
      originBundleId: _string(map['originBundleId']),
      importedAt: _date(map['importedAt']),
    );
  }

  @override
  List<Object?> get props => [
    id,
    interfaceName,
    outcome,
    passive,
    startedAt,
    finishedAt,
    duration,
    targetBssid,
    targetSsid,
    channel,
    exitCode,
    hashPath,
    capturePath,
    hashCount,
    eapolCount,
    pmkidCount,
    accessPointCount,
    clientCount,
    networks,
    error,
    originDeviceId,
    originDeviceLabel,
    originBundleId,
    importedAt,
  ];
}

HandshakeOutcome _outcome(Object? raw) {
  final name = raw?.toString();
  for (final value in HandshakeOutcome.values) {
    if (value.name == name) return value;
  }
  return HandshakeOutcome.none;
}

Map<String, dynamic>? _asMap(Object? raw) {
  if (raw is! Map) return null;
  return {for (final entry in raw.entries) '${entry.key}': entry.value};
}

List<Object?> _asList(Object? raw) => raw is List ? raw : const [];

String? _string(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw');
}

DateTime? _date(Object? raw) {
  final value = _string(raw);
  return value == null ? null : DateTime.tryParse(value);
}
