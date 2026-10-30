import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';

HashcatDevice buildDevice({
  HashcatDeviceType type = HashcatDeviceType.gpu,
  int deviceId = 1,
  String name = 'NVIDIA GeForce RTX 3060',
  String vendor = 'NVIDIA',
  int? memoryMb = 12288,
  String backendName = 'OpenCL',
}) {
  return HashcatDevice(
    backendName: backendName,
    deviceId: deviceId,
    type: type,
    name: name,
    vendor: vendor,
    memoryMb: memoryMb,
  );
}

void main() {
  group('HashcatDeviceType', () {
    test('cada tipo expone etiqueta y flag -D', () {
      expect(HashcatDeviceType.cpu.label, 'CPU');
      expect(HashcatDeviceType.cpu.backendDeviceTypeFlag, 1);
      expect(HashcatDeviceType.gpu.label, 'GPU');
      expect(HashcatDeviceType.gpu.backendDeviceTypeFlag, 2);
      expect(HashcatDeviceType.fpga.label, 'FPGA');
      expect(HashcatDeviceType.fpga.backendDeviceTypeFlag, 3);
      expect(HashcatDeviceType.other.label, 'Otro');
      expect(HashcatDeviceType.other.backendDeviceTypeFlag, 4);
    });

    test('fromName tolera mayúsculas, espacios y valores desconocidos', () {
      expect(HashcatDeviceType.fromName(' GPU '), HashcatDeviceType.gpu);
      expect(HashcatDeviceType.fromName('fpga'), HashcatDeviceType.fpga);
      expect(HashcatDeviceType.fromName('Other'), HashcatDeviceType.other);
      expect(HashcatDeviceType.fromName('tpu'), HashcatDeviceType.other);
      expect(HashcatDeviceType.fromName(null), HashcatDeviceType.other);
      expect(HashcatDeviceType.fromName(7), HashcatDeviceType.other);
    });
  });

  group('HashcatDevice', () {
    test('label incluye tipo, índice y nombre', () {
      final device = buildDevice();
      expect(device.label, 'GPU · #1 · NVIDIA GeForce RTX 3060');
    });

    test('label omite el nombre cuando está vacío', () {
      final device = buildDevice(name: '   ');
      expect(device.label, 'GPU · #1');
    });

    test('backendFlag omite el flag para dispositivos other', () {
      expect(buildDevice(type: HashcatDeviceType.cpu).backendFlag, 1);
      expect(buildDevice(type: HashcatDeviceType.gpu).backendFlag, 2);
      expect(buildDevice(type: HashcatDeviceType.fpga).backendFlag, 3);
      expect(buildDevice(type: HashcatDeviceType.other).backendFlag, isNull);
    });

    test('toMap/fromMap hace round-trip', () {
      final device = buildDevice();
      final copy = HashcatDevice.fromMap(device.toMap());
      expect(copy, device);
      expect(copy!.backendName, 'OpenCL');
      expect(copy.deviceId, 1);
      expect(copy.type, HashcatDeviceType.gpu);
      expect(copy.memoryMb, 12288);
    });

    test('fromMap tolera tipos y campos ausentes', () {
      final copy = HashcatDevice.fromMap({
        'backendName': ' CUDA ',
        'deviceId': '2',
        'type': 'CPU',
        'name': null,
        'vendor': null,
        'memoryMb': 2048.0,
      });
      expect(copy, isNotNull);
      expect(copy!.backendName, 'CUDA');
      expect(copy.deviceId, 2);
      expect(copy.type, HashcatDeviceType.cpu);
      expect(copy.name, '');
      expect(copy.vendor, '');
      expect(copy.memoryMb, 2048);

      final minimal = HashcatDevice.fromMap({
        'backendName': 'OpenCL',
        'deviceId': 3,
      });
      expect(minimal!.type, HashcatDeviceType.other);
      expect(minimal.memoryMb, isNull);
    });

    test('fromMap devuelve null para mapas inválidos', () {
      expect(HashcatDevice.fromMap(null), isNull);
      expect(HashcatDevice.fromMap('x'), isNull);
      expect(HashcatDevice.fromMap({'deviceId': 1}), isNull);
      expect(HashcatDevice.fromMap({'backendName': ''}), isNull);
      expect(
        HashcatDevice.fromMap({'backendName': 'OpenCL', 'deviceId': 'x'}),
        isNull,
      );
    });

    test('es value-equal', () {
      expect(buildDevice(), buildDevice());
      expect(buildDevice().hashCode, buildDevice().hashCode);
      expect(buildDevice(deviceId: 2), isNot(buildDevice()));
    });
  });
}
