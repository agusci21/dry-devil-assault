/// Persistencia cruda de la idempotencia de importaciones.
///
/// La clave es el id del `ImportedRef`
/// (`<bundleId>:<kind>:<sourceRecordId>`).
abstract interface class ISharingImportsStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<Map<String, dynamic>?> read(String key);

  Future<List<Map<String, dynamic>>> readAll();
}
