import 'package:equatable/equatable.dart';

/// Fechas de actividad de una red observadas en el historial persistido.
///
/// Es una entidad de solo lectura: la calcula
/// `LoadNetworkActivityUseCase` a partir de las capturas y de los trabajos de
/// hashcat, y no se guarda en Hive. Una fecha `null` significa que no existe
/// evidencia de esa actividad, nunca un cero ni una fecha inventada.
final class NetworkActivity extends Equatable {
  const NetworkActivity({
    this.bssid,
    this.ssid,
    this.lastCaptureAt,
    this.lastCrackedAt,
    this.lastFailedAt,
  });

  /// BSSID normalizado (minúsculas, separador `:`) o `null` cuando la red solo
  /// se conoce por SSID.
  final String? bssid;

  /// SSID tal como lo reportó la captura, o `null` si no se conoce.
  final String? ssid;

  /// Última captura de la red que dejó al menos un hash
  /// (`HandshakeRecord.hasHashes`).
  final DateTime? lastCaptureAt;

  /// Fecha de la captura cuyo `.22000` de esa red fue crackeado; no es la
  /// fecha del job de hashcat.
  final DateTime? lastCrackedAt;

  /// Última captura de la red terminada sin hash.
  ///
  /// Incluye, por decisión del operador, los desenlaces failed, cancelled y
  /// none: ninguno aporta un hash que crackear.
  final DateTime? lastFailedAt;

  @override
  List<Object?> get props => [
    bssid,
    ssid,
    lastCaptureAt,
    lastCrackedAt,
    lastFailedAt,
  ];
}

/// Normaliza un BSSID para usarlo como identidad: minúsculas y `:` como
/// separador. Devuelve `null` si queda vacío.
String? normalizeBssid(String? raw) {
  final value = raw?.trim().toLowerCase().replaceAll('-', ':');
  return value == null || value.isEmpty ? null : value;
}

/// Normaliza un SSID para usarlo como clave de búsqueda (sin distinguir
/// mayúsculas ni espacios de los extremos). El valor original se conserva en
/// [NetworkActivity.ssid] para mostrarlo.
String? normalizeSsid(String? raw) {
  final value = raw?.trim();
  return value == null || value.isEmpty ? null : value.toLowerCase();
}
