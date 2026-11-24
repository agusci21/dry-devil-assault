// SPDX-License-Identifier: AGPL-3.0-or-later

/// Publica el servicio `_drydevil._tcp` por mDNS/DNS-SD.
///
/// El cliente descubre el servidor de confianza sin conocer la IP ni el
/// puerto de antemano. La publicación es best-effort: si el sistema no tiene
/// Avahi, la implementación real se queda inactiva y el servidor HTTP sigue
/// funcionando con normalidad.
abstract interface class IMdnsPublisher {
  /// Publica el servicio apuntando al [port] TCP real del servidor.
  Future<void> start({required int port});

  /// Deja de publicar el servicio. Idempotente; nunca lanza.
  Future<void> stop();
}

/// Publicador inerte para tests y entornos sin Avahi.
///
/// No abre procesos ni toca la red: solo satisface el contrato para que el
/// composition root no dependa de una implementación concreta.
final class NoopMdnsPublisher implements IMdnsPublisher {
  const NoopMdnsPublisher();

  @override
  Future<void> start({required int port}) async {}

  @override
  Future<void> stop() async {}
}
