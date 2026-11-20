// SPDX-License-Identifier: AGPL-3.0-or-later

/// Registro de nonces de un solo uso para el pareo y el challenge de sesión.
///
/// El alcance ([scope]) separa los dominios: un nonce repetido en otro
/// dispositivo o pareo se considera nuevo. La implementación por defecto es en
/// memoria; no persiste ni hace I/O.
abstract interface class INonceStore {
  /// Registra [nonce] en [scope].
  ///
  /// Devuelve `true` si el nonce es nuevo (y queda registrado) o `false` si ya
  /// fue visto y todavía no expiró. Un nonce expirado se considera nuevo.
  bool consume({
    required String scope,
    required String nonce,
    Duration ttl = const Duration(minutes: 10),
  });

  /// Elimina todas las entradas expiradas.
  void purgeExpired();
}
