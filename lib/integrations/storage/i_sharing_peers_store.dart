/// Persistencia cruda de la libreta de peers de intercambio.
///
/// El repositorio mapea `SharingPeer` a un mapa JSON-like; este store solo
/// escribe, lee y borra documentos por clave.
abstract interface class ISharingPeersStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<List<Map<String, dynamic>>> readAll();

  Future<void> delete(String key);
}
