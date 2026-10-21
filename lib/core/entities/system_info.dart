import 'package:equatable/equatable.dart';

/// Snapshot of the host system (Raspberry Pi or any Linux host).
///
/// Immutable value object. Values are read at a single point in time by the
/// `SystemInfoSource` integration and mapped here by the repository.
final class SystemInfo extends Equatable {
  const SystemInfo({
    required this.hostname,
    required this.osName,
    required this.kernelVersion,
    required this.cpuModel,
    required this.uptimeSeconds,
    required this.loadAverage1m,
    required this.loadAverage5m,
    required this.loadAverage15m,
    required this.memoryTotalBytes,
    required this.memoryFreeBytes,
    required this.memoryAvailableBytes,
    required this.temperatureCelsius,
    required this.ipAddresses,
  });

  final String hostname;
  final String osName;
  final String kernelVersion;
  final String cpuModel;
  final int uptimeSeconds;
  final double loadAverage1m;
  final double loadAverage5m;
  final double loadAverage15m;
  final int memoryTotalBytes;
  final int memoryFreeBytes;
  final int memoryAvailableBytes;
  final double? temperatureCelsius;
  final List<String> ipAddresses;

  /// Fraction of memory currently in use (0..1), `null` if total is unknown.
  double? get memoryUsedRatio {
    if (memoryTotalBytes <= 0) return null;
    final used = memoryTotalBytes - memoryAvailableBytes;
    if (used < 0) return 0;
    return used / memoryTotalBytes;
  }

  SystemInfo copyWith({
    String? hostname,
    String? osName,
    String? kernelVersion,
    String? cpuModel,
    int? uptimeSeconds,
    double? loadAverage1m,
    double? loadAverage5m,
    double? loadAverage15m,
    int? memoryTotalBytes,
    int? memoryFreeBytes,
    int? memoryAvailableBytes,
    double? temperatureCelsius,
    List<String>? ipAddresses,
  }) {
    return SystemInfo(
      hostname: hostname ?? this.hostname,
      osName: osName ?? this.osName,
      kernelVersion: kernelVersion ?? this.kernelVersion,
      cpuModel: cpuModel ?? this.cpuModel,
      uptimeSeconds: uptimeSeconds ?? this.uptimeSeconds,
      loadAverage1m: loadAverage1m ?? this.loadAverage1m,
      loadAverage5m: loadAverage5m ?? this.loadAverage5m,
      loadAverage15m: loadAverage15m ?? this.loadAverage15m,
      memoryTotalBytes: memoryTotalBytes ?? this.memoryTotalBytes,
      memoryFreeBytes: memoryFreeBytes ?? this.memoryFreeBytes,
      memoryAvailableBytes: memoryAvailableBytes ?? this.memoryAvailableBytes,
      temperatureCelsius: temperatureCelsius ?? this.temperatureCelsius,
      ipAddresses: ipAddresses ?? this.ipAddresses,
    );
  }

  @override
  List<Object?> get props => [
    hostname,
    osName,
    kernelVersion,
    cpuModel,
    uptimeSeconds,
    loadAverage1m,
    loadAverage5m,
    loadAverage15m,
    memoryTotalBytes,
    memoryFreeBytes,
    memoryAvailableBytes,
    temperatureCelsius,
    ipAddresses,
  ];
}
