import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_output.dart';

import 'bettercap_service_test_fakes.dart';

BettercapRun _run({String id = 'run-1'}) {
  return BettercapRun(
    id: id,
    startedAt: DateTime(2026, 10, 30, 12),
    endedAt: DateTime(2026, 10, 30, 12, 5),
    interfaceName: 'eth0',
    targets: const [],
    techniques: const {},
    durationSeconds: 300,
    reason: BettercapStopReason.manual,
    result: BettercapRunResult.stopped,
  );
}

void main() {
  group('BettercapHistoryService.listRuns', () {
    test('devuelve las ejecuciones y reenvía el límite', () async {
      final runs = [_run(id: 'run-2'), _run()];
      final repository = FakeBettercapHistoryRepository()
        ..readResult = Success(runs);
      final service = BettercapHistoryService(repository: repository);

      final output = await service.listRuns(
        const ListBettercapRunsInput(limit: 10),
      );

      expect(output, isA<ListBettercapRunsSuccess>());
      expect((output as ListBettercapRunsSuccess).runs, same(runs));
      expect(repository.readCalls, 1);
      expect(repository.lastReadQuery?.limit, 10);
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapHistoryRepository()
        ..readResult = const Failure(CouldNotExecute('history_read_failed'));
      final service = BettercapHistoryService(repository: repository);

      final output = await service.listRuns(const ListBettercapRunsInput());

      expect(output, isA<ListBettercapRunsFailed>());
      expect(
        (output as ListBettercapRunsFailed).error.code,
        'history_read_failed',
      );
    });
  });

  group('BettercapHistoryService.saveRun', () {
    test('delega la ejecución en el repositorio', () async {
      final run = _run();
      final repository = FakeBettercapHistoryRepository();
      final service = BettercapHistoryService(repository: repository);

      final output = await service.saveRun(SaveBettercapRunInput(run));

      expect(output, isA<SaveBettercapRunSuccess>());
      expect(repository.saveCalls, 1);
      expect(repository.lastSaveQuery?.run, same(run));
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapHistoryRepository()
        ..saveResult = const Failure(CouldNotExecute('history_save_failed'));
      final service = BettercapHistoryService(repository: repository);

      final output = await service.saveRun(SaveBettercapRunInput(_run()));

      expect(output, isA<SaveBettercapRunFailed>());
      expect(
        (output as SaveBettercapRunFailed).error.code,
        'history_save_failed',
      );
    });
  });
}
