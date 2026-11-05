/// Boundary that writes the runtime environment consumed by the hotspot script.
abstract interface class IHotspotRuntimeFile {
  /// Writes `SSID`, `PASSWORD`, `HIDDEN`, `CHANNEL` and `IFACE` values.
  Future<void> write(Map<String, String> values);
}
