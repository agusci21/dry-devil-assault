import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_raw.dart';
import 'package:dry_devil/modules/home/repositories/system_info/query/get_system_info_query.dart';
import 'package:dry_devil/modules/home/repositories/system_info/system_info_repository.dart';

class _FakeSource implements ISystemInfoSource {
  _FakeSource(this.raw);
  final SystemInfoRaw raw;

  @override
  Future<SystemInfoRaw> read() async => raw;
}

class _ThrowingSource implements ISystemInfoSource {
  @override
  Future<SystemInfoRaw> read() async => throw Exception('boom');
}

SystemInfoRaw buildRaw({int? temperatureMilliCelsius = 45678}) {
  return SystemInfoRaw(
    hostname: 'pi',
    osName: 'Raspbian',
    kernelVersion: '6.1',
    cpuModel: 'Cortex-A53',
    uptimeSeconds: 90.4,
    loadAverage1m: 0.1,
    loadAverage5m: 0.2,
    loadAverage15m: 0.3,
    memoryTotalKb: 1000,
    memoryFreeKb: 300,
    memoryAvailableKb: 400,
    temperatureMilliCelsius: temperatureMilliCelsius,
    ipAddresses: const ['1.1.1.1'],
  );
}

void main() {
  group('SystemInfoRepository', () {
    test('maps a raw snapshot into the entity', () async {
      final repo = SystemInfoRepository(source: _FakeSource(buildRaw()));
      final result = await repo.getSystemInfo(const GetSystemInfoQuery());

      expect(result.isSuccess, isTrue);
      final info = result.valueOrNull!;
      expect(info.hostname, 'pi');
      expect(info.osName, 'Raspbian');
      expect(info.kernelVersion, '6.1');
      expect(info.cpuModel, 'Cortex-A53');
      expect(info.uptimeSeconds, 90);
      expect(info.loadAverage1m, 0.1);
      expect(info.loadAverage5m, 0.2);
      expect(info.loadAverage15m, 0.3);
      expect(info.memoryTotalBytes, 1000 * 1024);
      expect(info.memoryFreeBytes, 300 * 1024);
      expect(info.memoryAvailableBytes, 400 * 1024);
      expect(info.temperatureCelsius, closeTo(45.678, 0.001));
      expect(info.ipAddresses, ['1.1.1.1']);
    });

    test('maps a null temperature to null', () async {
      final repo = SystemInfoRepository(
        source: _FakeSource(buildRaw(temperatureMilliCelsius: null)),
      );
      final result = await repo.getSystemInfo(const GetSystemInfoQuery());
      expect((result.valueOrNull!).temperatureCelsius, isNull);
    });

    test('returns a Failure when the source throws', () async {
      final repo = SystemInfoRepository(source: _ThrowingSource());
      final result = await repo.getSystemInfo(const GetSystemInfoQuery());

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect((error as CouldNotExecute).code, 'system_info_read_failed');
    });
  });
}
