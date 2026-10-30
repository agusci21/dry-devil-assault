/// Persistencia cruda de los trabajos de hashcat.
///
/// El repositorio mapea la entidad a un mapa JSON-like; este store solo
/// escribe, lee y borra documentos por clave.
abstract interface class IHashcatJobStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<List<Map<String, dynamic>>> readAll();

  Future<void> delete(String key);
}
