import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_device_parser.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';

const _gpuOutput = '''
hashcat (v6.2.6) starting in backend information mode

OpenCL Info:
============

OpenCL Platform ID #1
  Vendor..: NVIDIA Corporation
  Name....: NVIDIA CUDA
  Version.: OpenCL 3.0 CUDA 12.0

  Backend Device ID #1
    Type...........: GPU
    Vendor ID......: 10de
    Vendor.........: NVIDIA Corporation
    Name...........: NVIDIA GeForce RTX 3060
    Version........: 460.89
    Processor(s)...: 28
    Clock..........: 1780
    Memory.Total...: 12288 MB (of 12288 MB)
    Memory.Free....: 11800 MB (of 12288 MB)
''';

void main() {
  test('parsea un dispositivo GPU completo', () {
    final devices = HashcatDeviceParser.parse(_gpuOutput);
    expect(devices, hasLength(1));
    final device = devices.single;
    expect(device.backendName, 'OpenCL');
    expect(device.deviceId, 1);
    expect(device.type, HashcatDeviceType.gpu);
    expect(device.name, 'NVIDIA GeForce RTX 3060');
    expect(device.vendor, 'NVIDIA Corporation');
    expect(device.memoryMb, 12288);
  });

  test('parsea CPU y GPU del mismo backend y ordena por índice', () {
    const output = '''
OpenCL Info:
  Backend Device ID #2
    Type...........: GPU
    Vendor.........: Intel
    Name...........: Intel UHD Graphics
    Memory.Total...: 3072 MB
  Backend Device ID #1
    Type...........: CPU
    Name...........: AMD Ryzen 3
    Memory.Total...: N/A
''';
    final devices = HashcatDeviceParser.parse(output);
    expect(devices.map((device) => device.deviceId), [1, 2]);
    expect(devices.first.type, HashcatDeviceType.cpu);
    expect(devices.first.memoryMb, isNull);
    expect(devices.last.type, HashcatDeviceType.gpu);
    expect(devices.last.memoryMb, 3072);
  });

  test('ordena por backend y luego por índice', () {
    const output = '''
OpenCL Info:
  Backend Device ID #1
    Type: GPU
    Name: OpenCL GPU
CUDA Info:
  Backend Device ID #2
    Type: GPU
    Name: CUDA GPU
''';
    final devices = HashcatDeviceParser.parse(output);
    expect(devices, hasLength(2));
    expect(devices.first.backendName, 'CUDA');
    expect(devices.first.name, 'CUDA GPU');
    expect(devices.last.backendName, 'OpenCL');
  });

  test('deduplica por backend e índice y gana el último', () {
    const output = '''
OpenCL Info:
  Backend Device ID #1
    Type: GPU
    Name: Primero
  Backend Device ID #1
    Type: GPU
    Name: Segundo
''';
    final devices = HashcatDeviceParser.parse(output);
    expect(devices, hasLength(1));
    expect(devices.single.name, 'Segundo');
  });

  test('tolera bloques incompletos, basura y salida vacía', () {
    expect(HashcatDeviceParser.parse(''), isEmpty);
    expect(HashcatDeviceParser.parse('No devices found'), isEmpty);
    expect(HashcatDeviceParser.parse('cualquier cosa\nsin formato'), isEmpty);
    expect(
      HashcatDeviceParser.parse('''
OpenCL Info:
  Backend Device ID #1
    basura sin dos puntos
'''),
      isEmpty,
    );
  });

  test('usa el nombre de la cabecera y tolera tipos y memoria raros', () {
    const output = '''
OpenCL Info:
  Backend Device ID #3: GPU heredada
    Type...........: ACELERADOR
    Vendor ID......: 8086
    Memory.Total...: desconocida
    Campo.Desconocido...: valor
''';
    final devices = HashcatDeviceParser.parse(output);
    expect(devices, hasLength(1));
    final device = devices.single;
    expect(device.deviceId, 3);
    expect(device.name, 'GPU heredada');
    expect(device.type, HashcatDeviceType.other);
    expect(device.vendor, '8086');
    expect(device.memoryMb, isNull);
  });

  test('prefiere Vendor sobre Vendor ID', () {
    const output = '''
OpenCL Info:
  Backend Device ID #1
    Type: GPU
    Vendor: Fabricante Real
    Vendor ID: 10de
    Name: GPU
''';
    final device = HashcatDeviceParser.parse(output).single;
    expect(device.vendor, 'Fabricante Real');
  });

  test('procesa líneas CRLF y solo CR', () {
    final crlf = _gpuOutput.replaceAll('\n', '\r\n');
    expect(HashcatDeviceParser.parse(crlf), hasLength(1));

    const onlyCr = 'OpenCL Info:\r  Backend Device ID #1\r'
        '    Type: CPU\r    Name: CPU local\r';
    final device = HashcatDeviceParser.parse(onlyCr).single;
    expect(device.type, HashcatDeviceType.cpu);
    expect(device.name, 'CPU local');
  });
}
