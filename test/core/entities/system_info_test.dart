import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/entities/system_info.dart';

SystemInfo buildInfo({
  String hostname = 'pi',
  int total = 1000,
  int available = 400,
  int free = 300,
  double? temperature = 45.6,
}) {
  return SystemInfo(
    hostname: hostname,
    osName: 'Raspbian',
    kernelVersion: '6.1',
    cpuModel: 'Cortex-A53',
    uptimeSeconds: 100,
    loadAverage1m: 0.1,
    loadAverage5m: 0.2,
    loadAverage15m: 0.3,
    memoryTotalBytes: total,
    memoryFreeBytes: free,
    memoryAvailableBytes: available,
    temperatureCelsius: temperature,
    ipAddresses: const ['192.168.1.2'],
  );
}

void main() {
  group('SystemInfo', () {
    test('is value-equal via props', () {
      expect(buildInfo(), equals(buildInfo()));
      expect(buildInfo().hashCode, buildInfo().hashCode);
    });

    test('is not equal when a field differs', () {
      expect(buildInfo(), isNot(equals(buildInfo(hostname: 'other'))));
    });

    test('copyWith replaces only the provided field', () {
      final a = buildInfo();
      final b = a.copyWith(hostname: 'other');
      expect(b.hostname, 'other');
      expect(b.osName, a.osName);
      expect(b.kernelVersion, a.kernelVersion);
      expect(b.cpuModel, a.cpuModel);
      expect(b.uptimeSeconds, a.uptimeSeconds);
      expect(b.loadAverage1m, a.loadAverage1m);
      expect(b.loadAverage5m, a.loadAverage5m);
      expect(b.loadAverage15m, a.loadAverage15m);
      expect(b.memoryTotalBytes, a.memoryTotalBytes);
      expect(b.memoryFreeBytes, a.memoryFreeBytes);
      expect(b.memoryAvailableBytes, a.memoryAvailableBytes);
      expect(b.temperatureCelsius, a.temperatureCelsius);
      expect(b.ipAddresses, a.ipAddresses);
    });

    test('copyWith with no arguments returns an equal copy', () {
      expect(buildInfo().copyWith(), equals(buildInfo()));
    });

    test('temperature can be null when constructed directly', () {
      final info = buildInfo(temperature: null);
      expect(info.temperatureCelsius, isNull);
    });

    group('memoryUsedRatio', () {
      test('computes used over total', () {
        expect(
          buildInfo(total: 1000, available: 400).memoryUsedRatio,
          closeTo(0.6, 0.001),
        );
      });

      test('returns null when total is not positive', () {
        expect(buildInfo(total: 0).memoryUsedRatio, isNull);
      });

      test('clamps negative used to zero', () {
        expect(buildInfo(total: 100, available: 200).memoryUsedRatio, 0);
      });
    });
  });
}
