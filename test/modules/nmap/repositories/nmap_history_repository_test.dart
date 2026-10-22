import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_nmap_history_store.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/find_all_nmap_scans_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/save_nmap_scan_command.dart';

import '../nmap_fixtures.dart';

final class _FakeStore implements INmapHistoryStore {
  final Map<String, Map<String, dynamic>> documents = {};
  Object? readError;
  Object? writeError;
  int writeCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> readAll() async {
    if (readError != null) throw readError!;
    return documents.values.toList();
  }

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    writeCalls++;
    if (writeError != null) throw writeError!;
    documents[key] = value;
  }
}

void main() {
  group('NmapHistoryRepository.save', () {
    test('stores the record under its id', () async {
      final store = _FakeStore();
      final repository = NmapHistoryRepository(store: store);
      final record = sampleScanRecord();

      final result = await repository.save(SaveNmapScanCommand(record));

      expect(result, isA<Success<bool>>());
      expect(result.valueOrNull, isTrue);
      expect(store.documents.keys, ['record-1']);
      expect(store.documents['record-1']?['command'], record.command);
      expect(store.writeCalls, 1);
    });

    test('maps a store failure to CouldNotExecute', () async {
      final store = _FakeStore()..writeError = StateError('disk full');
      final repository = NmapHistoryRepository(store: store);

      final result = await repository.save(
        SaveNmapScanCommand(sampleScanRecord()),
      );

      expect(result, isA<Failure<bool>>());
      expect(result.errorOrNull?.code, 'nmap_history_save_failed');
      expect(result.errorOrNull?.message, contains('disk full'));
    });
  });

  group('NmapHistoryRepository.findAll', () {
    test('returns valid records newest first', () async {
      final store = _FakeStore();
      final older = sampleScanRecord();
      final newer = NmapScanRecord(
        id: 'newer',
        command: older.command,
        targets: older.targets,
        outcome: NmapScanOutcome.failed,
        startedAt: older.finishedAt,
        finishedAt: older.finishedAt.add(const Duration(minutes: 1)),
        duration: const Duration(seconds: 2),
        savedAt: older.savedAt,
      );
      store.documents[older.id] = older.toMap();
      store.documents[newer.id] = newer.toMap();
      store.documents['broken'] = {'id': 'broken'};
      final repository = NmapHistoryRepository(store: store);

      final result = await repository.findAll(const FindAllNmapScansQuery());

      expect(result, isA<Success<List<NmapScanRecord>>>());
      expect(result.valueOrNull, [newer, older]);
    });

    test('returns an empty list for an empty store', () async {
      final repository = NmapHistoryRepository(store: _FakeStore());

      final result = await repository.findAll(const FindAllNmapScansQuery());

      expect(result.valueOrNull, isEmpty);
    });

    test('maps a store failure to CouldNotExecute', () async {
      final store = _FakeStore()..readError = StateError('hive broken');
      final repository = NmapHistoryRepository(store: store);

      final result = await repository.findAll(const FindAllNmapScansQuery());

      expect(result, isA<Failure<List<NmapScanRecord>>>());
      expect(result.errorOrNull?.code, 'nmap_history_load_failed');
      expect(result.errorOrNull?.message, contains('hive broken'));
    });
  });
}
