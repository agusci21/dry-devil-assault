/// Raw persistence boundary for the own WiFi hotspot configuration.
///
/// The repository maps the stored document to `HotspotConfig`; this store only
/// reads and writes a JSON-like map.
abstract interface class IHotspotStore {
  Future<Map<String, Object?>?> read();

  Future<void> write(Map<String, Object?> values);
}
