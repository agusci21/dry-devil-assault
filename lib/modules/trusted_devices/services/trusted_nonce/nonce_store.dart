// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/i_nonce_store.dart';

/// [INonceStore] en memoria, con reloj inyectable.
///
/// Cada alcance tiene su propio mapa de nonces, así no hace falta concatenar
/// scope y nonce ni asumir un separador. La purga es perezosa al consumir y
/// explícita en [purgeExpired].
final class NonceStore implements INonceStore {
  NonceStore({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Map<String, Map<String, DateTime>> _seen = {};

  @override
  bool consume({
    required String scope,
    required String nonce,
    Duration ttl = const Duration(minutes: 10),
  }) {
    final at = _now();
    final scoped = _seen[scope];
    final expiresAt = scoped?[nonce];
    if (expiresAt != null && expiresAt.isAfter(at)) return false;

    if (expiresAt != null) scoped!.remove(nonce);
    _seen.putIfAbsent(scope, () => <String, DateTime>{})[nonce] = at.add(ttl);
    return true;
  }

  @override
  void purgeExpired() {
    final at = _now();
    _seen.removeWhere((_, scoped) {
      scoped.removeWhere((_, expiresAt) => !expiresAt.isAfter(at));
      return scoped.isEmpty;
    });
  }
}
