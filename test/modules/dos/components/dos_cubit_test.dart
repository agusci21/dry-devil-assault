import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_cubit.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

final class _FakeDosService implements IDosService {
  final StreamController<DosSessionEvent> _events =
      StreamController<DosSessionEvent>.broadcast();

  @override
  Stream<DosSessionEvent> get events => _events.stream;

  @override
  DosSession? get activeSession => null;

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
    return const CheckDosCapabilitiesSuccess(
      DosCapabilities(isRoot: true, interfaces: ['eth0']),
    );
  }

  @override
  Future<StartDosAttackOutput> start(StartDosAttackInput input) async {
    return const StartDosAttackFailed(GenericError());
  }

  @override
  Future<StopDosAttackOutput> stop(StopDosAttackInput input) async {
    return const StopDosAttackSuccess(DosOutcome.cancelled, null);
  }

  @override
  Future<Result<List<DosRunRecord>>> history({int limit = 20}) async {
    return const Success<List<DosRunRecord>>(<DosRunRecord>[]);
  }

  Future<void> dispose() => _events.close();
}

final class _FakeSystemInfoService implements ISystemInfoService {
  int calls = 0;

  @override
  Future<GetSystemInfoOutput> getSystemInfo(GetSystemInfoInput input) async {
    calls++;
    return const GetSystemInfoSuccess(
      SystemInfo(
        hostname: 'host',
        osName: 'Linux',
        kernelVersion: '6.1',
        cpuModel: 'ARM',
        uptimeSeconds: 1,
        loadAverage1m: 0,
        loadAverage5m: 0,
        loadAverage15m: 0,
        memoryTotalBytes: 512,
        memoryFreeBytes: 256,
        memoryAvailableBytes: 256,
        temperatureCelsius: null,
        ipAddresses: ['192.168.1.50'],
      ),
    );
  }
}

void main() {
  test(
    'dhcp y mac no dependen de target; arp y tcp usan la IP local',
    () async {
      final service = _FakeDosService();
      final systemInfo = _FakeSystemInfoService();
      final cubit = DosCubit(
        service: service,
        catalog: const DosTechniqueCatalog(),
        systemInfo: systemInfo,
      );
      addTearDown(service.dispose);
      addTearDown(cubit.close);

      await cubit.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(systemInfo.calls, 1);

      const catalog = DosTechniqueCatalog();

      cubit.selectTechnique(catalog.byId('dhcp_starvation')!);
      expect(cubit.state.target, isEmpty);
      expect(cubit.state.missingReason, isNull);

      cubit.selectTechnique(catalog.byId('mac_flood')!);
      expect(cubit.state.target, isEmpty);
      expect(cubit.state.missingReason, isNull);

      cubit.selectTechnique(catalog.byId('arp_flood')!);
      expect(cubit.state.target, '192.168.1.50');

      cubit.selectTechnique(catalog.byId('tcp_exhaustion')!);
      expect(cubit.state.target, '192.168.1.50');
    },
  );
}
