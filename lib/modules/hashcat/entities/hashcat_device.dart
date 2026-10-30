import 'package:equatable/equatable.dart';

/// Tipo de dispositivo que hashcat puede usar como backend.
///
/// [backendDeviceTypeFlag] es el valor que se pasa con `-D`; el tipo [other]
/// no tiene un flag fiable y no se fuerza.
enum HashcatDeviceType {
  cpu(label: 'CPU', backendDeviceTypeFlag: 1),
  gpu(label: 'GPU', backendDeviceTypeFlag: 2),
  fpga(label: 'FPGA', backendDeviceTypeFlag: 3),
  other(label: 'Otro', backendDeviceTypeFlag: 4);

  const HashcatDeviceType({
    required this.label,
    required this.backendDeviceTypeFlag,
  });

  final String label;

  /// Valor de `hashcat -D`.
  final int backendDeviceTypeFlag;

  /// Resuelve un tipo persistido o devuelto por `hashcat -I`.
  ///
  /// Acepta mayúsculas y espacios sobrantes; lo desconocido cae en [other].
  static HashcatDeviceType fromName(Object? raw) {
    final name = raw?.toString().trim().toLowerCase();
    for (final type in values) {
      if (type.name == name) return type;
    }
    return other;
  }
}

/// Un dispositivo de cómputo listado por `hashcat -I`.
final class HashcatDevice extends Equatable {
  const HashcatDevice({
    required this.backendName,
    required this.deviceId,
    required this.type,
    required this.name,
    required this.vendor,
    this.memoryMb,
  });

  /// Backend que lo expone (`OpenCL`, `CUDA`, …).
  final String backendName;

  /// Índice dentro del backend.
  final int deviceId;

  final HashcatDeviceType type;

  /// Nombre legible devuelto por hashcat.
  final String name;

  final String vendor;

  /// Memoria total en MB, si hashcat la informa.
  final int? memoryMb;

  /// Etiqueta corta para listas y resúmenes.
  String get label {
    final parts = <String>[type.label, '#$deviceId'];
    final deviceName = name.trim();
    if (deviceName.isNotEmpty) parts.add(deviceName);
    return parts.join(' · ');
  }

  /// Flag de `-D` para este dispositivo, o `null` si no se debe forzar.
  int? get backendFlag =>
      type == HashcatDeviceType.other ? null : type.backendDeviceTypeFlag;

  Map<String, dynamic> toMap() {
    return {
      'backendName': backendName,
      'deviceId': deviceId,
      'type': type.name,
      'name': name,
      'vendor': vendor,
      'memoryMb': memoryMb,
    };
  }

  static HashcatDevice? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final map = {for (final entry in raw.entries) '${entry.key}': entry.value};
    final backendName = _string(map['backendName']);
    final deviceId = _int(map['deviceId']);
    if (backendName == null || deviceId == null) return null;
    return HashcatDevice(
      backendName: backendName,
      deviceId: deviceId,
      type: HashcatDeviceType.fromName(map['type']),
      name: _string(map['name']) ?? '',
      vendor: _string(map['vendor']) ?? '',
      memoryMb: _int(map['memoryMb']),
    );
  }

  @override
  List<Object?> get props => [
    backendName,
    deviceId,
    type,
    name,
    vendor,
    memoryMb,
  ];
}

String? _string(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw');
}
