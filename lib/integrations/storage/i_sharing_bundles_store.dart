/// Persistencia cruda del historial de paquetes de intercambio.
abstract interface class ISharingBundlesStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<List<Map<String, dynamic>>> readAll();
}
