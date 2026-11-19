import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';

/// Quién produjo el paquete y con qué versión de la app/protocolo.
final class SharingOrigin extends Equatable {
  const SharingOrigin({
    required this.deviceId,
    this.deviceLabel = '',
    this.hostname = '',
    this.appVersion = '',
    this.protocolVersion = 1,
  });

  final String deviceId;
  final String deviceLabel;
  final String hostname;
  final String appVersion;
  final int protocolVersion;

  String get displayLabel {
    final label = deviceLabel.trim();
    if (label.isNotEmpty) return label;
    final host = hostname.trim();
    if (host.isNotEmpty) return host;
    return deviceId;
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'deviceLabel': deviceLabel,
      'hostname': hostname,
      'appVersion': appVersion,
      'protocolVersion': protocolVersion,
    };
  }

  static SharingOrigin? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final deviceId = sharingString(map['deviceId']);
    if (deviceId == null) return null;
    return SharingOrigin(
      deviceId: deviceId,
      deviceLabel: sharingString(map['deviceLabel']) ?? '',
      hostname: sharingString(map['hostname']) ?? '',
      appVersion: sharingString(map['appVersion']) ?? '',
      protocolVersion: sharingInt(map['protocolVersion']) ?? 1,
    );
  }

  @override
  List<Object?> get props => [
    deviceId,
    deviceLabel,
    hostname,
    appVersion,
    protocolVersion,
  ];
}

/// Notas de autorización que viajan con el paquete.
final class SharingAuthorization extends Equatable {
  const SharingAuthorization({this.scopeNote, this.operatorNote});

  final String? scopeNote;
  final String? operatorNote;

  Map<String, dynamic> toMap() {
    return {
      if (scopeNote != null) 'scopeNote': scopeNote,
      if (operatorNote != null) 'operatorNote': operatorNote,
    };
  }

  static SharingAuthorization fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return const SharingAuthorization();
    return SharingAuthorization(
      scopeNote: sharingString(map['scopeNote']),
      operatorNote: sharingString(map['operatorNote']),
    );
  }

  @override
  List<Object?> get props => [scopeNote, operatorNote];
}

/// Rol de un artefacto dentro del paquete.
enum SharingArtifactRole { hash, capture, potfile, report }

SharingArtifactRole? _artifactRole(Object? raw) {
  final name = sharingName(raw);
  for (final role in SharingArtifactRole.values) {
    if (sharingName(role.name) == name) return role;
  }
  return null;
}

/// Captura referenciada por el manifest.
///
/// `record` es el mapa de `HandshakeRecord` v2 **sin** `hashPath` ni
/// `capturePath` locales; el importador los reconstruye a partir de
/// [hashEntryId] y [captureEntryId].
final class SharingCaptureRef extends Equatable {
  const SharingCaptureRef({
    required this.sourceRecordId,
    required this.record,
    required this.hashEntryId,
    this.captureEntryId,
  });

  final String sourceRecordId;
  final Map<String, dynamic> record;
  final String hashEntryId;
  final String? captureEntryId;

  Map<String, dynamic> toMap() {
    return {
      'sourceRecordId': sourceRecordId,
      'record': record,
      'hashEntryId': hashEntryId,
      if (captureEntryId != null) 'captureEntryId': captureEntryId,
    };
  }

  static SharingCaptureRef? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final sourceRecordId = sharingString(map['sourceRecordId']);
    final record = sharingMap(map['record']);
    final hashEntryId = sharingString(map['hashEntryId']);
    if (sourceRecordId == null || record == null || hashEntryId == null) {
      return null;
    }
    return SharingCaptureRef(
      sourceRecordId: sourceRecordId,
      record: record,
      hashEntryId: hashEntryId,
      captureEntryId: sharingString(map['captureEntryId']),
    );
  }

  @override
  List<Object?> get props => [
    sourceRecordId,
    _recordKey(record),
    hashEntryId,
    captureEntryId,
  ];
}

/// Trabajo de hashcat referenciado por el manifest (sin rutas locales).
final class SharingJobRef extends Equatable {
  const SharingJobRef({
    required this.sourceJobId,
    required this.hashEntryId,
    required this.createdAt,
    this.hashMode = 0,
    this.ssid,
    this.targetLabel = '',
    this.finishedAt,
    this.findingsCount = 0,
  });

  final String sourceJobId;
  final String hashEntryId;
  final int hashMode;
  final String? ssid;
  final String targetLabel;
  final DateTime createdAt;
  final DateTime? finishedAt;
  final int findingsCount;

  Map<String, dynamic> toMap() {
    return {
      'sourceJobId': sourceJobId,
      'hashEntryId': hashEntryId,
      'hashMode': hashMode,
      if (ssid != null) 'ssid': ssid,
      'targetLabel': targetLabel,
      'createdAt': sharingDateString(createdAt),
      if (finishedAt != null) 'finishedAt': sharingDateString(finishedAt),
      'findingsCount': findingsCount,
    };
  }

  static SharingJobRef? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final sourceJobId = sharingString(map['sourceJobId']);
    final hashEntryId = sharingString(map['hashEntryId']);
    if (sourceJobId == null || hashEntryId == null) return null;
    return SharingJobRef(
      sourceJobId: sourceJobId,
      hashEntryId: hashEntryId,
      hashMode: sharingInt(map['hashMode']) ?? 0,
      ssid: sharingString(map['ssid']),
      targetLabel: sharingString(map['targetLabel']) ?? '',
      createdAt: sharingDateOrEpoch(map['createdAt']),
      finishedAt: sharingDate(map['finishedAt']),
      findingsCount: sharingInt(map['findingsCount']) ?? 0,
    );
  }

  @override
  List<Object?> get props => [
    sourceJobId,
    hashEntryId,
    hashMode,
    ssid,
    targetLabel,
    createdAt,
    finishedAt,
    findingsCount,
  ];
}

/// Entrada del inventario de artefactos (`artifacts/<sha256>.<ext>`).
final class SharingArtifactEntry extends Equatable {
  const SharingArtifactEntry({
    required this.id,
    required this.path,
    required this.role,
    required this.sha256,
    this.size = 0,
    this.ext = '',
  });

  final String id;
  final String path;
  final SharingArtifactRole role;
  final String sha256;
  final int size;
  final String ext;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'path': path,
      'role': role.name,
      'sha256': sha256,
      'size': size,
      'ext': ext,
    };
  }

  static SharingArtifactEntry? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final id = sharingString(map['id']);
    final path = sharingString(map['path']);
    final sha256 = sharingString(map['sha256']);
    if (id == null || path == null || sha256 == null) return null;
    return SharingArtifactEntry(
      id: id,
      path: path,
      role: _artifactRole(map['role']) ?? SharingArtifactRole.report,
      sha256: sha256.toLowerCase(),
      size: sharingInt(map['size']) ?? 0,
      ext: sharingString(map['ext']) ?? '',
    );
  }

  @override
  List<Object?> get props => [id, path, role, sha256, size, ext];
}

/// Resultado de cracking que viaja en `manifest.json` y `results.json`.
final class SharingResultEntry extends Equatable {
  const SharingResultEntry({
    required this.hashKey,
    required this.rawHash,
    required this.password,
    required this.crackedAt,
    required this.sourceDeviceId,
    this.sourceJobId,
  });

  final String hashKey;
  final String rawHash;
  final String password;
  final DateTime crackedAt;
  final String sourceDeviceId;
  final String? sourceJobId;

  Map<String, dynamic> toMap() {
    return {
      'hashKey': hashKey,
      'rawHash': rawHash,
      'password': password,
      'crackedAt': sharingDateString(crackedAt),
      'sourceDeviceId': sourceDeviceId,
      if (sourceJobId != null) 'sourceJobId': sourceJobId,
    };
  }

  static SharingResultEntry? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final hashKey = sharingString(map['hashKey']);
    final rawHash = sharingString(map['rawHash']);
    if (hashKey == null || rawHash == null) return null;
    return SharingResultEntry(
      hashKey: hashKey,
      rawHash: rawHash,
      password: map['password']?.toString() ?? '',
      crackedAt: sharingDateOrEpoch(map['crackedAt']),
      sourceDeviceId: sharingString(map['sourceDeviceId']) ?? '',
      sourceJobId: sharingString(map['sourceJobId']),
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
  ];
}

/// `manifest.json` del paquete `.ddshare` (versión 1).
final class SharingManifest extends Equatable {
  const SharingManifest({
    required this.bundleId,
    required this.createdAt,
    required this.origin,
    this.authorization = const SharingAuthorization(),
    this.captures = const [],
    this.jobs = const [],
    this.entries = const [],
    this.results = const [],
  });

  /// Única versión de manifest soportada por este código.
  static const int schemaVersion = 1;

  final String bundleId;
  final DateTime createdAt;
  final SharingOrigin origin;
  final SharingAuthorization authorization;
  final List<SharingCaptureRef> captures;
  final List<SharingJobRef> jobs;
  final List<SharingArtifactEntry> entries;
  final List<SharingResultEntry> results;

  SharingArtifactEntry? entryById(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': schemaVersion,
      'bundleId': bundleId,
      'createdAt': sharingDateString(createdAt),
      'origin': origin.toMap(),
      'authorization': authorization.toMap(),
      'captures': [for (final capture in captures) capture.toMap()],
      'jobs': [for (final job in jobs) job.toMap()],
      'entries': [for (final entry in entries) entry.toMap()],
      'results': [for (final result in results) result.toMap()],
    };
  }

  /// Lector tolerante. Devuelve `null` si el manifest es inválido o si la
  /// `schemaVersion` no es la soportada.
  static SharingManifest? fromMap(Object? raw) {
    final parsed = parse(raw);
    return parsed is SharingManifestParsed ? parsed.manifest : null;
  }

  /// Variante tipada de [fromMap] para que el caso de uso distinga un paquete
  /// de otra versión de uno corrupto sin usar excepciones.
  static SharingManifestParseResult parse(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) {
      return const SharingManifestInvalid(
        InvalidOperation('sharing_manifest_invalid'),
      );
    }
    final version = sharingInt(map['schemaVersion']);
    if (version != null && version != schemaVersion) {
      return const SharingManifestInvalid(
        InvalidOperation('sharing_manifest_schema_unsupported'),
      );
    }
    final bundleId = sharingString(map['bundleId']);
    final createdAt = sharingDate(map['createdAt']);
    final origin = SharingOrigin.fromMap(map['origin']);
    if (bundleId == null || createdAt == null || origin == null) {
      return const SharingManifestInvalid(
        InvalidOperation('sharing_manifest_invalid'),
      );
    }

    final captures = <SharingCaptureRef>[];
    for (final item in sharingList(map['captures'])) {
      final capture = SharingCaptureRef.fromMap(item);
      if (capture != null) captures.add(capture);
    }
    final jobs = <SharingJobRef>[];
    for (final item in sharingList(map['jobs'])) {
      final job = SharingJobRef.fromMap(item);
      if (job != null) jobs.add(job);
    }
    final entries = <SharingArtifactEntry>[];
    for (final item in sharingList(map['entries'])) {
      final entry = SharingArtifactEntry.fromMap(item);
      if (entry != null) entries.add(entry);
    }
    final results = <SharingResultEntry>[];
    for (final item in sharingList(map['results'])) {
      final result = SharingResultEntry.fromMap(item);
      if (result != null) results.add(result);
    }

    return SharingManifestParsed(
      SharingManifest(
        bundleId: bundleId,
        createdAt: createdAt,
        origin: origin,
        authorization: SharingAuthorization.fromMap(map['authorization']),
        captures: captures,
        jobs: jobs,
        entries: entries,
        results: results,
      ),
    );
  }

  @override
  List<Object?> get props => [
    bundleId,
    createdAt,
    origin,
    authorization,
    captures,
    jobs,
    entries,
    results,
  ];
}

/// Resultado tipado de [SharingManifest.parse].
sealed class SharingManifestParseResult {
  const SharingManifestParseResult();
}

final class SharingManifestParsed extends SharingManifestParseResult {
  const SharingManifestParsed(this.manifest);

  final SharingManifest manifest;
}

final class SharingManifestInvalid extends SharingManifestParseResult {
  const SharingManifestInvalid(this.error);

  final AppError error;
}

/// Clave estable de un mapa de record para `Equatable` (el orden de las claves
/// no debe alterar la igualdad).
String _recordKey(Map<String, dynamic> record) {
  final entries = record.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return entries.map((entry) => '${entry.key}=${entry.value}').join('|');
}
