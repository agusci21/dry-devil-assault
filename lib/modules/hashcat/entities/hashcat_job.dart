import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// Centinela para distinguir "no provisto" de `null` en [HashcatJob.copyWith].
const Object _unset = Object();

/// Par de hash y contraseña recuperados desde el potfile/outfile.
///
/// Las contraseñas nunca se escriben en el documento del job ni en el log; la
/// UI las muestra enmascaradas salvo que el operador pida el detalle.
final class HashcatFinding extends Equatable {
  const HashcatFinding({required this.hash, required this.password});

  final String hash;
  final String password;

  /// Contraseña con solo dos caracteres visibles en cada extremo.
  String get maskedPassword {
    if (password.isEmpty) return '';
    if (password.length <= 4) return '•' * password.length;
    const visible = 2;
    return '${password.substring(0, visible)}'
        '${'•' * (password.length - visible * 2)}'
        '${password.substring(password.length - visible)}';
  }

  Map<String, dynamic> toMap() => {'hash': hash, 'password': password};

  static HashcatFinding? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final map = {for (final entry in raw.entries) '${entry.key}': entry.value};
    final hash = _string(map['hash']);
    if (hash == null) return null;
    return HashcatFinding(
      hash: hash,
      password: map['password']?.toString() ?? '',
    );
  }

  @override
  List<Object?> get props => [hash, password];
}

/// Trabajo de cracking persistido en la caja `hashcat_jobs`.
final class HashcatJob extends Equatable {
  const HashcatJob({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.targetLabel,
    required this.hashPath,
    required this.hashMode,
    required this.profileId,
    required this.wordlistPath,
    required this.wordlistSource,
    required this.ruleIds,
    required this.deviceId,
    required this.deviceName,
    required this.deviceType,
    required this.autoPauseEnabled,
    required this.tempThresholdC,
    required this.status,
    required this.sessionName,
    required this.restoreFilePath,
    required this.potfilePath,
    required this.outfilePath,
    this.ssid,
    this.progressDone = 0,
    this.progressTotal = 0,
    this.recoveredHashes = 0,
    this.totalHashes = 0,
    this.maxTemperatureC,
    this.exitCode,
    this.error,
    this.startedAt,
    this.finishedAt,
    this.findings = const [],
  });

  /// Versión del documento persistido. Una versión desconocida se descarta.
  static const int schemaVersion = 1;

  static final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(
    0,
    isUtc: true,
  );

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String targetLabel;
  final String? ssid;
  final String hashPath;
  final int hashMode;
  final String profileId;
  final String wordlistPath;
  final HashcatWordlistSource wordlistSource;
  final List<String> ruleIds;
  final int deviceId;
  final String deviceName;
  final HashcatDeviceType deviceType;
  final bool autoPauseEnabled;
  final int tempThresholdC;
  final HashcatJobStatus status;
  final int progressDone;
  final int progressTotal;
  final int recoveredHashes;
  final int totalHashes;
  final double? maxTemperatureC;
  final String sessionName;
  final String restoreFilePath;
  final String potfilePath;
  final String outfilePath;
  final int? exitCode;
  final String? error;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final List<HashcatFinding> findings;

  /// Progreso acotado a `0..1`; `0` si aún no hay total conocido.
  double get progressFraction {
    if (progressTotal <= 0) return 0;
    return (progressDone / progressTotal).clamp(0.0, 1.0).toDouble();
  }

  /// Indica si el job puede reanudarse con el restore nativo de hashcat.
  ///
  /// Es una comprobación puramente de estado: la existencia del archivo la
  /// valida el repositorio.
  bool get isResumable => switch (status) {
    HashcatJobStatus.paused ||
    HashcatJobStatus.pausedThermal ||
    HashcatJobStatus.stopped => true,
    _ => false,
  };

  HashcatJob copyWith({
    String? id,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? targetLabel,
    Object? ssid = _unset,
    String? hashPath,
    int? hashMode,
    String? profileId,
    String? wordlistPath,
    HashcatWordlistSource? wordlistSource,
    List<String>? ruleIds,
    int? deviceId,
    String? deviceName,
    HashcatDeviceType? deviceType,
    bool? autoPauseEnabled,
    int? tempThresholdC,
    HashcatJobStatus? status,
    int? progressDone,
    int? progressTotal,
    int? recoveredHashes,
    int? totalHashes,
    Object? maxTemperatureC = _unset,
    String? sessionName,
    String? restoreFilePath,
    String? potfilePath,
    String? outfilePath,
    Object? exitCode = _unset,
    Object? error = _unset,
    Object? startedAt = _unset,
    Object? finishedAt = _unset,
    List<HashcatFinding>? findings,
  }) {
    return HashcatJob(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      targetLabel: targetLabel ?? this.targetLabel,
      ssid: identical(ssid, _unset) ? this.ssid : ssid as String?,
      hashPath: hashPath ?? this.hashPath,
      hashMode: hashMode ?? this.hashMode,
      profileId: profileId ?? this.profileId,
      wordlistPath: wordlistPath ?? this.wordlistPath,
      wordlistSource: wordlistSource ?? this.wordlistSource,
      ruleIds: ruleIds ?? this.ruleIds,
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      deviceType: deviceType ?? this.deviceType,
      autoPauseEnabled: autoPauseEnabled ?? this.autoPauseEnabled,
      tempThresholdC: tempThresholdC ?? this.tempThresholdC,
      status: status ?? this.status,
      progressDone: progressDone ?? this.progressDone,
      progressTotal: progressTotal ?? this.progressTotal,
      recoveredHashes: recoveredHashes ?? this.recoveredHashes,
      totalHashes: totalHashes ?? this.totalHashes,
      maxTemperatureC: identical(maxTemperatureC, _unset)
          ? this.maxTemperatureC
          : (maxTemperatureC as num?)?.toDouble(),
      sessionName: sessionName ?? this.sessionName,
      restoreFilePath: restoreFilePath ?? this.restoreFilePath,
      potfilePath: potfilePath ?? this.potfilePath,
      outfilePath: outfilePath ?? this.outfilePath,
      exitCode: identical(exitCode, _unset) ? this.exitCode : exitCode as int?,
      error: identical(error, _unset) ? this.error : error as String?,
      startedAt: identical(startedAt, _unset)
          ? this.startedAt
          : startedAt as DateTime?,
      finishedAt: identical(finishedAt, _unset)
          ? this.finishedAt
          : finishedAt as DateTime?,
      findings: findings ?? this.findings,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': schemaVersion,
      'id': id,
      'createdAt': _dateString(createdAt),
      'updatedAt': _dateString(updatedAt),
      'targetLabel': targetLabel,
      'ssid': ssid,
      'hashPath': hashPath,
      'hashMode': hashMode,
      'profileId': profileId,
      'wordlistPath': wordlistPath,
      'wordlistSource': wordlistSource.name,
      'ruleIds': ruleIds,
      'deviceId': deviceId,
      'deviceName': deviceName,
      'deviceType': deviceType.name,
      'autoPauseEnabled': autoPauseEnabled,
      'tempThresholdC': tempThresholdC,
      'status': status.name,
      'progressDone': progressDone,
      'progressTotal': progressTotal,
      'recoveredHashes': recoveredHashes,
      'totalHashes': totalHashes,
      'maxTemperatureC': maxTemperatureC,
      'sessionName': sessionName,
      'restoreFilePath': restoreFilePath,
      'potfilePath': potfilePath,
      'outfilePath': outfilePath,
      'exitCode': exitCode,
      'error': error,
      'startedAt': _dateString(startedAt),
      'finishedAt': _dateString(finishedAt),
      'findings': [for (final finding in findings) finding.toMap()],
    };
  }

  /// Reconstruye un job tolerando documentos antiguos o incompletos.
  ///
  /// Devuelve `null` si falta `id` o `hashPath`, o si la `schemaVersion` no es
  /// la soportada.
  static HashcatJob? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final map = {for (final entry in raw.entries) '${entry.key}': entry.value};
    final id = _string(map['id']);
    final hashPath = _string(map['hashPath']);
    if (id == null || hashPath == null) return null;

    final version = _int(map['schemaVersion']);
    if (version != null && version != schemaVersion) return null;

    final createdAt = _date(map['createdAt']) ?? _epoch;
    final findings = <HashcatFinding>[];
    for (final item in _asList(map['findings'])) {
      final finding = HashcatFinding.fromMap(item);
      if (finding != null) findings.add(finding);
    }
    final ruleIds = <String>[];
    for (final rule in _asList(map['ruleIds'])) {
      final value = _string(rule);
      if (value != null) ruleIds.add(value);
    }

    return HashcatJob(
      id: id,
      createdAt: createdAt,
      updatedAt: _date(map['updatedAt']) ?? createdAt,
      targetLabel: _string(map['targetLabel']) ?? '',
      ssid: _string(map['ssid']),
      hashPath: hashPath,
      hashMode: _int(map['hashMode']) ?? 0,
      profileId: _string(map['profileId']) ?? 'balanced',
      wordlistPath: _string(map['wordlistPath']) ?? '',
      wordlistSource: HashcatWordlistSource.fromName(map['wordlistSource']),
      ruleIds: ruleIds,
      deviceId: _int(map['deviceId']) ?? 0,
      deviceName: _string(map['deviceName']) ?? '',
      deviceType: HashcatDeviceType.fromName(map['deviceType']),
      autoPauseEnabled: _bool(map['autoPauseEnabled']) ?? false,
      tempThresholdC: _int(map['tempThresholdC']) ?? 80,
      status: HashcatJobStatus.fromName(map['status']),
      progressDone: _int(map['progressDone']) ?? 0,
      progressTotal: _int(map['progressTotal']) ?? 0,
      recoveredHashes: _int(map['recoveredHashes']) ?? 0,
      totalHashes: _int(map['totalHashes']) ?? 0,
      maxTemperatureC: _double(map['maxTemperatureC']),
      sessionName: _string(map['sessionName']) ?? '',
      restoreFilePath: _string(map['restoreFilePath']) ?? '',
      potfilePath: _string(map['potfilePath']) ?? '',
      outfilePath: _string(map['outfilePath']) ?? '',
      exitCode: _int(map['exitCode']),
      error: _string(map['error']),
      startedAt: _date(map['startedAt']),
      finishedAt: _date(map['finishedAt']),
      findings: findings,
    );
  }

  @override
  List<Object?> get props => [
    id,
    createdAt,
    updatedAt,
    targetLabel,
    ssid,
    hashPath,
    hashMode,
    profileId,
    wordlistPath,
    wordlistSource,
    ruleIds,
    deviceId,
    deviceName,
    deviceType,
    autoPauseEnabled,
    tempThresholdC,
    status,
    progressDone,
    progressTotal,
    recoveredHashes,
    totalHashes,
    maxTemperatureC,
    sessionName,
    restoreFilePath,
    potfilePath,
    outfilePath,
    exitCode,
    error,
    startedAt,
    finishedAt,
    findings,
  ];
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

double? _double(Object? raw) {
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  return double.tryParse('$raw');
}

bool? _bool(Object? raw) {
  if (raw is bool) return raw;
  final value = raw?.toString().trim().toLowerCase();
  if (value == 'true') return true;
  if (value == 'false') return false;
  return null;
}

DateTime? _date(Object? raw) {
  final value = _string(raw);
  return value == null ? null : DateTime.tryParse(value);
}

String? _dateString(DateTime? value) => value?.toUtc().toIso8601String();
