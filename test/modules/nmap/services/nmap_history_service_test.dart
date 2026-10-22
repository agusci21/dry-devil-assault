import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/i_nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/find_all_nmap_scans_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/save_nmap_scan_command.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/nmap_history_service.dart';

import '../nmap_fixtures.dart';

final class _FakeRepository implements INmapHistoryRepository {
  Result<bool> saveResult = const Success(true);
  Result<List<NmapScanRecord>> findResult = const Success([]);
  int saveCalls = 0;
  int findCalls = 0;
  SaveNmapScanCommand? lastCommand;

  @override
  Future<Result<bool>> save(SaveNmapScanCommand command) async {
    saveCalls++;
    lastCommand = command;
    return saveResult;
  }

  @override
  Future<Result<List<NmapScanRecord>>> findAll(
    FindAllNmapScansQuery query,
  ) async {
    findCalls++;
    return findResult;
  }
}

void main() {
  group('NmapHistoryService.save', () {
    test('maps success', () async {
      final repository = _FakeRepository();
      final service = NmapHistoryService(repository: repository);
      final record = sampleScanRecord();

      final output = await service.save(SaveNmapScanInput(record));

      expect(output, isA<SaveNmapScanSuccess>());
      expect(repository.saveCalls, 1);
      expect(repository.lastCommand?.record, record);
    });

    test('maps failure', () async {
      final repository = _FakeRepository()
        ..saveResult = const Failure(CouldNotExecute('save_failed'));
      final service = NmapHistoryService(repository: repository);

      final output = await service.save(SaveNmapScanInput(sampleScanRecord()));

      expect(output, isA<SaveNmapScanFailed>());
      expect((output as SaveNmapScanFailed).error.code, 'save_failed');
    });
  });

  group('NmapHistoryService.load', () {
    test('maps success', () async {
      final records = [sampleScanRecord()];
      final repository = _FakeRepository()..findResult = Success(records);
      final service = NmapHistoryService(repository: repository);

      final output = await service.load(const GetNmapHistoryInput());

      expect(output, isA<GetNmapHistorySuccess>());
      expect((output as GetNmapHistorySuccess).records, records);
      expect(repository.findCalls, 1);
    });

    test('maps failure', () async {
      final repository = _FakeRepository()
        ..findResult = const Failure(CouldNotExecute('load_failed'));
      final service = NmapHistoryService(repository: repository);

      final output = await service.load(const GetNmapHistoryInput());

      expect(output, isA<GetNmapHistoryFailed>());
      expect((output as GetNmapHistoryFailed).error.code, 'load_failed');
    });
  });
}
