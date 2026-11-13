/// Raw persistence boundary for DoS run history.
///
/// The repository maps domain records to maps; this store only writes, reads
/// and deletes JSON-like documents.
abstract interface class IDosHistoryStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<List<Map<String, dynamic>>> readAll();

  Future<void> delete(Iterable<String> keys);
}
