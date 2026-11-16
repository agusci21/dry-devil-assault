import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';

/// One entry of the DoS run history.
///
/// It deliberately stores no payload contents, credentials or local paths.
/// The record is serialized with [toJson] and read back with [fromJson] by the
/// Hive-backed history repository.
final class DosRunRecord extends Equatable {
  const DosRunRecord({
    required this.id,
    required this.startedAt,
    required this.techniqueId,
    required this.family,
    required this.target,
    required this.outcome,
    this.finishedAt,
    this.port,
    this.durationSeconds,
    this.rate,
    this.concurrency,
    this.interfaceName,
    this.bssid,
    this.spoofSource,
    this.exitCode,
    this.errorCode,
    this.options = const {},
  });

  final String id;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String techniqueId;
  final DosFamily family;
  final String target;
  final int? port;
  final int? durationSeconds;
  final int? rate;
  final int? concurrency;
  final String? interfaceName;
  final String? bssid;
  final String? spoofSource;
  final int? exitCode;
  final DosOutcome outcome;
  final String? errorCode;

  /// Only primitive operational flags are persisted here (no payloads or
  /// local filesystem paths).
  final Map<String, Object?> options;

  Duration? get duration => finishedAt?.difference(startedAt);

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'startedAt': startedAt.toUtc().toIso8601String(),
      'finishedAt': finishedAt?.toUtc().toIso8601String(),
      'techniqueId': techniqueId,
      'family': family.name,
      'target': target,
      'port': port,
      'durationSeconds': durationSeconds,
      'rate': rate,
      'concurrency': concurrency,
      'interfaceName': interfaceName,
      'bssid': bssid,
      'spoofSource': spoofSource,
      'exitCode': exitCode,
      'outcome': outcome.name,
      'errorCode': errorCode,
      'options': options,
    };
  }

  /// Tolerant reader for persisted documents.
  ///
  /// Missing or unparsable required fields make the whole entry invalid and it
  /// is skipped (`null`); optional fields degrade to `null`.
  static DosRunRecord? fromJson(Map<String, dynamic> json) {
    final id = _string(json['id']);
    final startedAt = _date(json['startedAt']);
    final techniqueId = _string(json['techniqueId']);
    final family = _family(json['family']);
    final target = _target(json['target']);
    final outcome = _outcome(json['outcome']);
    if (id == null ||
        startedAt == null ||
        techniqueId == null ||
        family == null ||
        target == null ||
        outcome == null) {
      return null;
    }

    return DosRunRecord(
      id: id,
      startedAt: startedAt,
      finishedAt: _date(json['finishedAt']),
      techniqueId: techniqueId,
      family: family,
      target: target,
      port: _int(json['port']),
      durationSeconds: _int(json['durationSeconds']),
      rate: _int(json['rate']),
      concurrency: _int(json['concurrency']),
      interfaceName: _string(json['interfaceName']),
      bssid: _string(json['bssid']),
      spoofSource: _string(json['spoofSource']),
      exitCode: _int(json['exitCode']),
      outcome: outcome,
      errorCode: _string(json['errorCode']),
      options: _options(json['options']),
    );
  }

  @override
  List<Object?> get props => [
    id,
    startedAt,
    finishedAt,
    techniqueId,
    family,
    target,
    port,
    durationSeconds,
    rate,
    concurrency,
    interfaceName,
    bssid,
    spoofSource,
    exitCode,
    outcome,
    errorCode,
    _optionsKey(options),
  ];
}

String _optionsKey(Map<String, Object?> options) {
  final entries = options.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return entries.map((entry) => '${entry.key}=${entry.value}').join('|');
}

Map<String, Object?> _options(Object? raw) {
  if (raw is! Map) return const {};
  final options = <String, Object?>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    if (key is! String) continue;
    final value = entry.value;
    if (value == null || value is String || value is num || value is bool) {
      options[key] = value;
    }
  }
  return options;
}

/// Required target value.
///
/// The key must exist and be a `String`: local techniques (DHCP starvation,
/// MAC flood) legitimately persist an empty target. A missing key or a
/// non-string value keeps the whole record invalid, matching the tolerant
/// reader contract.
String? _target(Object? raw) => raw is String ? raw.trim() : null;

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

DosFamily? _family(Object? raw) {
  final name = _string(raw);
  if (name == null) return null;
  for (final family in DosFamily.values) {
    if (family.name == name) return family;
  }
  return null;
}

DosOutcome? _outcome(Object? raw) {
  final name = _string(raw);
  if (name == null) return null;
  for (final outcome in DosOutcome.values) {
    if (outcome.name == name) return outcome;
  }
  return null;
}
