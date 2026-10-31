/// Reserva un puerto efímero en loopback para la API REST de Bettercap.
abstract interface class IPortAllocator {
  /// Devuelve un puerto libre en `127.0.0.1`.
  ///
  /// Si el sistema no permite reservarlo lanza `CouldNotExecute`, que el
  /// repositorio del motor normaliza a `AppError`.
  Future<int> allocate();
}
