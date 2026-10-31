/// Callback de parada ordenada de un recurso.
typedef ShutdownCallback = Future<void> Function();

/// Coordina el apagado ordenado de los recursos de larga vida (motor, logs…).
///
/// El motor registra su parada al arrancar y la desregistra al parar. El cierre
/// de la app ejecuta [run] una sola vez, en orden LIFO.
abstract interface class IAppShutdownCoordinator {
  /// Añade [callback] al final de la pila de parada.
  void register(ShutdownCallback callback);

  /// Elimina [callback] si todavía está registrado. No-op si no existe.
  void unregister(ShutdownCallback callback);

  /// Ejecuta los callbacks pendientes en orden LIFO. Idempotente.
  Future<void> run();
}
