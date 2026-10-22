/// Raw persistence boundary for nmap scan history.
///
/// The repository maps domain records to maps; this store only writes and reads
/// JSON-like documents.
abstract interface class INmapHistoryStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<List<Map<String, dynamic>>> readAll();
}
