/// Lectores tolerantes compartidos por las entidades de `sharing`.
///
/// Son funciones puras (sin Flutter ni I/O). Mantienen el mismo contrato que el
/// resto del repositorio: los campos opcionales degradan a `null`/valor por
/// defecto y un campo obligatorio inválido hace que la entidad se descarte.
library;

Map<String, dynamic>? sharingMap(Object? raw) {
  if (raw is! Map) return null;
  return {for (final entry in raw.entries) '${entry.key}': entry.value};
}

List<Object?> sharingList(Object? raw) => raw is List ? raw : const [];

String? sharingString(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? sharingInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw');
}

bool? sharingBool(Object? raw) {
  if (raw is bool) return raw;
  final value = sharingString(raw)?.toLowerCase();
  if (value == 'true') return true;
  if (value == 'false') return false;
  return null;
}

DateTime? sharingDate(Object? raw) {
  final value = sharingString(raw);
  return value == null ? null : DateTime.tryParse(value);
}

DateTime sharingDateOrEpoch(Object? raw) {
  return sharingDate(raw) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

String? sharingDateString(DateTime? value) => value?.toUtc().toIso8601String();

/// Normaliza un nombre de enum persistido para compararlo sin distinguir
/// separadores (`paused_thermal` == `pausedThermal`).
String sharingName(Object? raw) {
  return (raw?.toString() ?? '').toLowerCase().replaceAll(
    RegExp('[^a-z0-9]'),
    '',
  );
}
