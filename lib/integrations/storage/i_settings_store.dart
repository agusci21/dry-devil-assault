/// Raw persistence boundary for application settings.
///
/// The repository maps the stored document to [AppSettings]; this store only
/// reads and writes a JSON-like map.
abstract interface class ISettingsStore {
  Future<Map<String, Object?>?> read();

  Future<void> write(Map<String, Object?> values);
}
