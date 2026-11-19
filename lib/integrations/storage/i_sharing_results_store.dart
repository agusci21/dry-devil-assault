/// Persistencia cruda de las contraseñas recuperadas (propias o importadas).
abstract interface class ISharingResultsStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<List<Map<String, dynamic>>> readAll();
}
