import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/home/repositories/system_info/i_system_info_repository.dart';
import 'package:dry_devil/modules/home/repositories/system_info/query/get_system_info_query.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/home/services/system_info/system_info_service.dart';

class _FakeRepository implements ISystemInfoRepository {
  _FakeRepository(this.result);
  final Result<SystemInfo> result;

  @override
  Future<Result<SystemInfo>> getSystemInfo(GetSystemInfoQuery query) async =>
      result;
}

SystemInfo buildInfo() {
  return const SystemInfo(
    hostname: 'pi',
    osName: 'Raspbian',
    kernelVersion: '6.1',
    cpuModel: 'Cortex-A53',
    uptimeSeconds: 100,
    loadAverage1m: 0.1,
    loadAverage5m: 0.2,
    loadAverage15m: 0.3,
    memoryTotalBytes: 1000,
    memoryFreeBytes: 300,
    memoryAvailableBytes: 400,
    temperatureCelsius: 45.6,
    ipAddresses: ['1.1.1.1'],
  );
}

void main() {
  group('SystemInfoService', () {
    test('maps a repository Success to GetSystemInfoSuccess', () async {
      final info = buildInfo();
      final service = SystemInfoService(
        repository: _FakeRepository(Success(info)),
      );

      final output = await service.getSystemInfo(const GetSystemInfoInput());

      expect(output, isA<GetSystemInfoSuccess>());
      expect((output as GetSystemInfoSuccess).info, info);
    });

    test('maps a repository Failure to GetSystemInfoFailed', () async {
      const error = NotFound('x');
      final service = SystemInfoService(
        repository: _FakeRepository(const Failure(error)),
      );

      final output = await service.getSystemInfo(const GetSystemInfoInput());

      expect(output, isA<GetSystemInfoFailed>());
      expect((output as GetSystemInfoFailed).error, isA<NotFound>());
    });
  });
}
