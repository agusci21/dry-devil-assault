/// Raw, loosely-typed values read from the host OS.
///
/// Produced by `ISystemInfoSource` and mapped into the `SystemInfo` domain
/// entity by the repository. Keeping the raw shape separate from the entity
/// preserves the data-boundary (integration → repository → domain).
final class SystemInfoRaw {
  const SystemInfoRaw({
    required this.hostname,
    required this.osName,
    required this.kernelVersion,
    required this.cpuModel,
    required this.uptimeSeconds,
    required this.loadAverage1m,
    required this.loadAverage5m,
    required this.loadAverage15m,
    required this.memoryTotalKb,
    required this.memoryFreeKb,
    required this.memoryAvailableKb,
    required this.temperatureMilliCelsius,
    required this.ipAddresses,
  });

  final String hostname;
  final String osName;
  final String kernelVersion;
  final String cpuModel;
  final double uptimeSeconds;
  final double loadAverage1m;
  final double loadAverage5m;
  final double loadAverage15m;
  final int memoryTotalKb;
  final int memoryFreeKb;
  final int memoryAvailableKb;
  final int? temperatureMilliCelsius;
  final List<String> ipAddresses;
}
