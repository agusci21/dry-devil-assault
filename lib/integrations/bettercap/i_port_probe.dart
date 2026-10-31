/// Comprueba si un puerto de loopback está ocupado sin dejar el socket abierto.
abstract interface class IPortProbe {
  /// `true` cuando el puerto no se puede enlazar en `127.0.0.1`.
  Future<bool> isBusy(int port);

  /// Subconjunto ocupado de [ports], en el mismo orden de entrada.
  Future<Set<int>> busyPorts(Iterable<int> ports);
}
