// SPDX-License-Identifier: AGPL-3.0-or-later

/// Persistencia cruda de los dispositivos de confianza.
///
/// El repositorio mapea `TrustedDevice` a un mapa JSON-like; este store solo
/// escribe, lee y borra documentos por clave. No conoce reglas de dominio.
abstract interface class ITrustedDevicesStore {
  Future<void> write(String key, Map<String, dynamic> value);

  /// Devuelve `null` si la clave no existe.
  Future<Map<String, dynamic>?> read(String key);

  Future<List<Map<String, dynamic>>> readAll();

  Future<void> delete(String key);
}
