import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_cubit.dart';
import 'package:dry_devil/modules/home/components/system_info_panel/cubit/system_info_state.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

class _FakeService implements ISystemInfoService {
  _FakeService(this.output);
  final GetSystemInfoOutput output;

  @override
  Future<GetSystemInfoOutput> getSystemInfo(GetSystemInfoInput input) async =>
      output;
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
  group('SystemInfoCubit', () {
    test('starts in the initial state', () {
      final cubit = SystemInfoCubit(
        service: _FakeService(GetSystemInfoSuccess(buildInfo())),
      );
      expect(cubit.state, isA<SystemInfoInitial>());
    });

    test('load emits loading then loaded', () async {
      final info = buildInfo();
      final cubit = SystemInfoCubit(
        service: _FakeService(GetSystemInfoSuccess(info)),
      );

      final future = cubit.load();
      expect(cubit.state, isA<SystemInfoLoading>());
      await future;
      expect(cubit.state, isA<SystemInfoLoaded>());
      expect((cubit.state as SystemInfoLoaded).info, info);
    });

    test('load emits failed when the service fails', () async {
      final cubit = SystemInfoCubit(
        service: _FakeService(const GetSystemInfoFailed(GenericError())),
      );

      await cubit.load();

      expect(cubit.state, isA<SystemInfoFailed>());
      expect((cubit.state as SystemInfoFailed).error.code, 'unexpected_error');
    });
  });
}
