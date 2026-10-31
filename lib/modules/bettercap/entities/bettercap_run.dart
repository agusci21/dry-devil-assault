import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'bettercap_engine_phase.dart';
import 'bettercap_host.dart';
import 'bettercap_technique.dart';

/// Ejecución terminada que se guarda en el historial (`bettercap_runs`).
final class BettercapRun extends Equatable {
  const BettercapRun({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.interfaceName,
    required this.targets,
    required this.techniques,
    required this.durationSeconds,
    required this.reason,
    required this.result,
    this.eventCounts = const {},
    this.exportPath,
    this.errorCode,
  });

  /// Versión del documento persistido.
  static const int schemaVersion = 1;

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final String interfaceName;
  final List<BettercapRunTarget> targets;
  final Set<BettercapTechnique> techniques;
  final int durationSeconds;
  final BettercapStopReason reason;
  final BettercapRunResult result;

  /// Contadores por tag de evento.
  final Map<String, int> eventCounts;

  /// Ruta del JSONL exportado, si se exportó.
  final String? exportPath;

  /// Código normalizado del fallo, si lo hubo.
  final String? errorCode;

  /// Clave Hive del run.
  String get key => 'run_$id';

  /// Técnicas en orden declarado.
  List<BettercapTechnique> get orderedTechniques =>
      BettercapTechnique.ordered(techniques);

  /// Suma de los contadores de eventos.
  int get eventTotal => eventCounts.values.fold(0, (sum, value) => sum + value);

  /// Serializa el run con `schema_version: 1`.
  Map<String, dynamic> toJson() {
    return {
      'schema_version': schemaVersion,
      'id': id,
      'started_at': startedAt.toUtc().toIso8601String(),
      'ended_at': endedAt.toUtc().toIso8601String(),
      'interface_name': interfaceName,
      'targets': [for (final target in targets) target.toJson()],
      'techniques': [for (final technique in orderedTechniques) technique.id],
      'duration_seconds': durationSeconds,
      'reason': reason.name,
      'result': result.name,
      'event_counts': eventCounts,
      if (exportPath != null) 'export_path': exportPath,
      if (errorCode != null) 'error_code': errorCode,
    };
  }

  /// Parsea un mapa o una cadena JSON de forma tolerante.
  ///
  /// Devuelve `null` si el valor no es un objeto, falta [id]/[startedAt] o la
  /// versión de esquema es desconocida. Campos faltantes toman defaults sanos.
  static BettercapRun? fromJson(Object? raw) {
    final map = _asMap(raw);
    if (map == null) return null;

    final version = _int(map['schema_version']);
    if (version != null && version != schemaVersion) return null;

    final id = _text(map['id']);
    final startedAt = _date(map['started_at']);
    if (id == null || startedAt == null) return null;

    final endedAt = _date(map['ended_at']) ?? startedAt;
    final rawTargets = map['targets'];
    final targets = <BettercapRunTarget>[];
    if (rawTargets is Iterable) {
      for (final rawTarget in rawTargets) {
        final target = BettercapRunTarget.fromJson(rawTarget);
        if (target != null) targets.add(target);
      }
    }

    return BettercapRun(
      id: id,
      startedAt: startedAt,
      endedAt: endedAt,
      interfaceName: _text(map['interface_name']) ?? '',
      targets: List.unmodifiable(targets),
      techniques: BettercapTechnique.parseAll(
        map['techniques'] is Iterable ? map['techniques'] as Iterable : null,
      ),
      durationSeconds: _nonNegative(map['duration_seconds']),
      reason: _reason(map['reason']),
      result: _result(map['result']),
      eventCounts: _counts(map['event_counts']),
      exportPath: _text(map['export_path']),
      errorCode: _text(map['error_code']),
    );
  }

  BettercapRun copyWith({
    String? id,
    DateTime? startedAt,
    DateTime? endedAt,
    String? interfaceName,
    List<BettercapRunTarget>? targets,
    Set<BettercapTechnique>? techniques,
    int? durationSeconds,
    BettercapStopReason? reason,
    BettercapRunResult? result,
    Map<String, int>? eventCounts,
    String? exportPath,
    String? errorCode,
  }) {
    return BettercapRun(
      id: id ?? this.id,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      interfaceName: interfaceName ?? this.interfaceName,
      targets: targets ?? this.targets,
      techniques: techniques ?? this.techniques,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      reason: reason ?? this.reason,
      result: result ?? this.result,
      eventCounts: eventCounts ?? this.eventCounts,
      exportPath: exportPath ?? this.exportPath,
      errorCode: errorCode ?? this.errorCode,
    );
  }

  @override
  List<Object?> get props => [
    id,
    startedAt,
    endedAt,
    interfaceName,
    targets
        .map((target) => '${target.mac}|${target.ipv4}|${target.hostname}')
        .join(','),
    BettercapTechnique.idsOf(techniques).join(','),
    durationSeconds,
    reason,
    result,
    (eventCounts.keys.toList()..sort())
        .map((key) => '$key=${eventCounts[key]}')
        .join(','),
    exportPath,
    errorCode,
  ];
}

Map<dynamic, dynamic>? _asMap(Object? raw) {
  Object? value = raw;
  if (value is String) {
    try {
      value = jsonDecode(value);
    } on FormatException {
      return null;
    }
  }
  return value is Map ? value : null;
}

String? _text(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

DateTime? _date(Object? raw) {
  if (raw is DateTime) return raw;
  final value = _text(raw);
  return value == null ? null : DateTime.tryParse(value);
}

int? _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(_text(raw) ?? '');
}

int _nonNegative(Object? raw) {
  final value = _int(raw) ?? 0;
  return value < 0 ? 0 : value;
}

BettercapStopReason _reason(Object? raw) {
  final value = _text(raw)?.toLowerCase();
  for (final reason in BettercapStopReason.values) {
    if (reason.name.toLowerCase() == value) return reason;
  }
  return BettercapStopReason.failed;
}

BettercapRunResult _result(Object? raw) {
  final value = _text(raw)?.toLowerCase();
  for (final result in BettercapRunResult.values) {
    if (result.name.toLowerCase() == value) return result;
  }
  return BettercapRunResult.failed;
}

Map<String, int> _counts(Object? raw) {
  if (raw is! Map) return const {};
  final result = <String, int>{};
  for (final entry in raw.entries) {
    final key = _text(entry.key);
    if (key == null) continue;
    result[key] = _nonNegative(entry.value);
  }
  return Map.unmodifiable(result);
}
