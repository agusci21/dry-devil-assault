import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';

/// Parser de la salida en texto de `hashcat -I`.
///
/// Tolera bloques incompletos, basura y plataformas sin dispositivos. Nunca
/// lanza: lo que no se puede interpretar se descarta.
abstract final class HashcatDeviceParser {
  static final RegExp _deviceHeader = RegExp(
    r'^Backend Device ID #(\d+)(?:\s*:\s*(.*))?$',
  );
  static final RegExp _backendHeader = RegExp(
    r'^(OpenCL|CUDA|HIP|Vulkan)\b.*(?:Info|Platform)',
  );
  static final RegExp _field = RegExp(r'^([^:]+):\s*(.*)$');

  static List<HashcatDevice> parse(String output) {
    final devices = <String, HashcatDevice>{};
    var backend = 'OpenCL';
    _DeviceDraft? draft;

    void flush() {
      final current = draft;
      if (current == null) return;
      final device = current.build(backend);
      if (device != null) {
        devices['$backend#${device.deviceId}'] = device;
      }
      draft = null;
    }

    for (final rawLine in output.split(RegExp(r'\r?\n|\r'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final header = _deviceHeader.firstMatch(line);
      if (header != null) {
        flush();
        draft = _DeviceDraft(
          deviceId: int.parse(header.group(1)!),
          headerName: header.group(2)?.trim() ?? '',
        );
        continue;
      }

      final backendMatch = _backendHeader.firstMatch(line);
      if (backendMatch != null) {
        flush();
        backend = backendMatch.group(1)!;
        draft = null;
        continue;
      }

      final current = draft;
      if (current == null) continue;

      final field = _field.firstMatch(line);
      if (field == null) continue;
      final key = field.group(1)!.replaceAll(RegExp(r'[\s.]+$'), '').trim();
      final value = field.group(2)!.trim();
      current.hasData = true;
      switch (key.toLowerCase()) {
        case 'type':
          current.type = HashcatDeviceType.fromName(value);
        case 'name':
          current.name = value;
        case 'vendor':
          current.vendor = value;
        case 'vendor id':
          if (current.vendor.isEmpty) current.vendor = value;
        case 'memory.total':
          current.memoryMb = _memory(value);
      }
    }
    flush();

    return devices.values.toList()
      ..sort((a, b) {
        final byBackend = a.backendName.toLowerCase().compareTo(
          b.backendName.toLowerCase(),
        );
        if (byBackend != 0) return byBackend;
        return a.deviceId.compareTo(b.deviceId);
      });
  }

  static int? _memory(String value) {
    final match = RegExp(
      r'([\d.]+)\s*MB',
      caseSensitive: false,
    ).firstMatch(value);
    if (match == null) return null;
    return double.tryParse(match.group(1)!)?.round();
  }
}

final class _DeviceDraft {
  _DeviceDraft({required this.deviceId, required this.headerName})
    : hasData = headerName.isNotEmpty;

  final int deviceId;
  final String headerName;
  HashcatDeviceType type = HashcatDeviceType.other;
  String name = '';
  String vendor = '';
  int? memoryMb;
  bool hasData;

  HashcatDevice? build(String backendName) {
    if (!hasData) return null;
    return HashcatDevice(
      backendName: backendName,
      deviceId: deviceId,
      type: type,
      name: name.isNotEmpty ? name : headerName,
      vendor: vendor,
      memoryMb: memoryMb,
    );
  }
}
