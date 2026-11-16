import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_process_handle.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/repositories/dos/i_dos_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/dos_start_command.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/probe_dos_capabilities_query.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/i_dos_history_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/find_dos_history_query.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/save_dos_run_command.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/supervisor/dos_process_supervisor.dart';

final class _FakeDosRepository implements IDosRepository {
  _FakeDosRepository(this.handle);

  final DosProcessHandle handle;
  int probeCalls = 0;
  int startCalls = 0;

  @override
  Future<Result<DosCapabilities>> probeCapabilities(
    ProbeDosCapabilitiesQuery query,
  ) async {
    probeCalls++;
    return const Success<DosCapabilities>(
      DosCapabilities(
        isRoot: true,
        tools: {
          DosToolId.macof: DosToolStatus(
            toolId: DosToolId.macof,
            installed: true,
            version: '1.0',
          ),
        },
        interfaces: ['eth0'],
      ),
    );
  }

  @override
  Future<Result<DosProcessHandle>> start(DosStartCommand command) async {
    startCalls++;
    return Success(handle);
  }
}

final class _FakeHistoryRepository implements IDosHistoryRepository {
  DosRunRecord? saved;
  int saveCalls = 0;

  @override
  Future<Result<bool>> save(SaveDosRunCommand command) async {
    saveCalls++;
    saved = command.record;
    return const Success(true);
  }

  @override
  Future<Result<List<DosRunRecord>>> findAll(FindDosHistoryQuery query) async {
    return const Success<List<DosRunRecord>>(<DosRunRecord>[]);
  }
}

void main() {
  test('una corrida resource persiste interfaceName y count', () async {
    final handle = DosProcessHandle(
      stdoutLines: const Stream.empty(),
      stderrLines: const Stream.empty(),
      exitCode: Future<int>.value(0),
      interrupt: () {},
      kill: () {},
    );
    final repository = _FakeDosRepository(handle);
    final history = _FakeHistoryRepository();
    final supervisor = DosProcessSupervisor(repository: repository);
    addTearDown(supervisor.dispose);
    final service = DosService(
      repository: repository,
      historyRepository: history,
      catalog: const DosTechniqueCatalog(),
      supervisor: supervisor,
    );

    final finished = service.events
        .where((event) => event is DosSessionFinished)
        .first;

    final output = await service.start(
      const StartDosAttackInput(
        config: DosRunConfig(
          techniqueId: 'mac_flood',
          target: '',
          params: {'interface': 'eth0', 'count': 500, 'duration': 1},
        ),
        confirmed: true,
      ),
    );

    expect(output, isA<StartDosAttackSuccess>());
    await finished;

    expect(history.saveCalls, 1);
    final record = history.saved;
    expect(record, isNotNull);
    expect(record!.target, isEmpty);
    expect(record.interfaceName, 'eth0');
    expect(record.options['count'], 500);
  });

  test('rechaza una interfaz que el sistema no detectó', () async {
    final handle = DosProcessHandle(
      stdoutLines: const Stream.empty(),
      stderrLines: const Stream.empty(),
      exitCode: Future<int>.value(0),
      interrupt: () {},
      kill: () {},
    );
    final repository = _FakeDosRepository(handle);
    final history = _FakeHistoryRepository();
    final supervisor = DosProcessSupervisor(repository: repository);
    addTearDown(supervisor.dispose);
    final service = DosService(
      repository: repository,
      historyRepository: history,
      catalog: const DosTechniqueCatalog(),
      supervisor: supervisor,
    );

    final output = await service.start(
      const StartDosAttackInput(
        config: DosRunConfig(
          techniqueId: 'mac_flood',
          target: '',
          params: {'interface': 'wlan9', 'count': 10, 'duration': 1},
        ),
        confirmed: true,
      ),
    );

    expect(output, isA<StartDosAttackFailed>());
    expect(
      (output as StartDosAttackFailed).error.code,
      'dos_invalid_interface',
    );
    expect(repository.startCalls, 0);
  });
}
