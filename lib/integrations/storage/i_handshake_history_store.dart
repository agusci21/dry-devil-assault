/// Raw persistence boundary for handshake capture history.
abstract interface class IHandshakeHistoryStore {
  Future<void> write(String key, Map<String, dynamic> value);

  Future<List<Map<String, dynamic>>> readAll();
}
