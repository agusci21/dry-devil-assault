import 'package:equatable/equatable.dart';

/// Origen del diccionario elegido para un trabajo de hashcat.
enum HashcatWordlistSource {
  system(label: 'Sistema'),
  bundled(label: 'Incluido'),
  custom(label: 'Personalizado'),
  ssid(label: 'SSID del objetivo');

  const HashcatWordlistSource({required this.label});

  final String label;

  /// Resuelve un origen persistido; lo desconocido cae en [system].
  static HashcatWordlistSource fromName(Object? raw) {
    final name = raw?.toString().trim().toLowerCase();
    for (final source in values) {
      if (source.name == name) return source;
    }
    return system;
  }
}

/// Un diccionario disponible para el asistente.
///
/// El diccionario del sistema se referencia por ruta y nunca se copia. El
/// derivado del SSID vive en el directorio del job (`candidates.txt`).
final class HashcatWordlist extends Equatable {
  const HashcatWordlist({
    required this.name,
    required this.path,
    required this.source,
    this.sizeBytes,
  });

  /// Bytes medios por línea usados para estimar el número de candidatos.
  static const int averageLineBytes = 10;

  final String name;
  final String path;
  final HashcatWordlistSource source;
  final int? sizeBytes;

  /// Estimación del número de líneas, o `null` si no se conoce el tamaño.
  int? get approxLines {
    final bytes = sizeBytes;
    if (bytes == null || bytes <= 0) return null;
    return bytes ~/ averageLineBytes;
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'path': path,
      'source': source.name,
      'sizeBytes': sizeBytes,
    };
  }

  static HashcatWordlist? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final map = {for (final entry in raw.entries) '${entry.key}': entry.value};
    final name = _string(map['name']);
    final path = _string(map['path']);
    if (name == null || path == null) return null;
    return HashcatWordlist(
      name: name,
      path: path,
      source: HashcatWordlistSource.fromName(map['source']),
      sizeBytes: _int(map['sizeBytes']),
    );
  }

  @override
  List<Object?> get props => [name, path, source, sizeBytes];
}

String? _string(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw');
}
