import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/delete_run_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/read_runs_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/save_run_query.dart';

import 'bettercap_history_test_fakes.dart';

void main() {
  group('BettercapHistoryRepository.save', () {
    test('guarda el run serializado bajo run_<id>', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      final run = sampleRun();

      final result = await repository.save(SaveBettercapRunQuery(run));

      expect(result, isA<Success<void>>());
      expect(store.writeRunCalls, 1);
      expect(store.runs.keys, ['run_${run.id}']);
      expect(store.runs['run_${run.id}']?['schema_version'], 1);
      expect(store.runs['run_${run.id}']?['id'], run.id);
    });

    test('hace upsert por id y no duplica', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      final run = sampleRun();

      await repository.save(SaveBettercapRunQuery(run));
      await repository.save(
        SaveBettercapRunQuery(run.copyWith(interfaceName: 'wlan0')),
      );

      expect(store.runs, hasLength(1));
      expect(store.runs['run_${run.id}']?['interface_name'], 'wlan0');
    });

    test('purga de 55 a 50 eliminando las más antiguas', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      final base = DateTime.utc(2026, 10, 30, 8);

      for (var index = 0; index < 55; index++) {
        await repository.save(
          SaveBettercapRunQuery(
            sampleRun(
              id: 'run-$index',
              startedAt: base.add(Duration(minutes: index)),
            ),
          ),
        );
      }

      expect(store.runs, hasLength(50));
      expect(store.runs.containsKey('run_run-0'), isFalse);
      expect(store.runs.containsKey('run_run-4'), isFalse);
      expect(store.runs.containsKey('run_run-5'), isTrue);
      expect(store.runs.containsKey('run_run-54'), isTrue);
      expect(store.deleteRunCalls, 5);
    });

    test('mapea el fallo del store a GenericError', () async {
      final store = FakeBettercapStore()
        ..writeRunError = StateError('hive roto');
      final repository = BettercapHistoryRepository(store: store);

      final result = await repository.save(SaveBettercapRunQuery(sampleRun()));

      expect(result, isA<Failure<void>>());
      expect(result.errorOrNull?.code, 'unexpected_error');
    });

    test('mapea un fallo de lectura durante la purga', () async {
      final store = FakeBettercapStore()..readRunsError = StateError('lectura');
      final repository = BettercapHistoryRepository(store: store);

      final result = await repository.save(SaveBettercapRunQuery(sampleRun()));

      expect(result, isA<Failure<void>>());
      expect(store.deleteRunCalls, 0);
    });
  });

  group('BettercapHistoryRepository.read', () {
    test('devuelve las ejecuciones más recientes primero', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      final older = sampleRun(
        id: 'older',
        startedAt: DateTime.utc(2026, 10, 30, 10),
      );
      final newer = sampleRun(
        id: 'newer',
        startedAt: DateTime.utc(2026, 10, 30, 11),
      );
      await repository.save(SaveBettercapRunQuery(older));
      await repository.save(SaveBettercapRunQuery(newer));

      final result = await repository.read(const ReadBettercapRunsQuery());

      expect(result.valueOrNull, [newer, older]);
    });

    test('aplica el límite pedido', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      final base = DateTime.utc(2026, 10, 30, 8);
      for (var index = 0; index < 3; index++) {
        await repository.save(
          SaveBettercapRunQuery(
            sampleRun(
              id: 'run-$index',
              startedAt: base.add(Duration(minutes: index)),
            ),
          ),
        );
      }

      final result = await repository.read(
        const ReadBettercapRunsQuery(limit: 2),
      );

      expect(result.valueOrNull, hasLength(2));
      expect(result.valueOrNull?.first.id, 'run-2');
      expect(result.valueOrNull?.last.id, 'run-1');
    });

    test('acota el límite al tope del historial', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      await repository.save(SaveBettercapRunQuery(sampleRun()));

      final result = await repository.read(
        const ReadBettercapRunsQuery(limit: 500),
      );

      expect(result.valueOrNull, hasLength(1));
    });

    test('ignora documentos corruptos', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      await repository.save(SaveBettercapRunQuery(sampleRun()));
      store.runs['run_corrupt'] = {'id': 'corrupt'};
      store.runs['run_otro'] = {'schema_version': 99, 'id': 'otro'};

      final result = await repository.read(const ReadBettercapRunsQuery());

      expect(result.valueOrNull, hasLength(1));
      expect(result.valueOrNull?.single.id, sampleRun().id);
    });

    test('devuelve lista vacía sin documentos', () async {
      final repository = BettercapHistoryRepository(
        store: FakeBettercapStore(),
      );

      final result = await repository.read(const ReadBettercapRunsQuery());

      expect(result.valueOrNull, isEmpty);
    });

    test('mapea el fallo de lectura a GenericError', () async {
      final store = FakeBettercapStore()..readRunsError = StateError('hive');
      final repository = BettercapHistoryRepository(store: store);

      final result = await repository.read(const ReadBettercapRunsQuery());

      expect(result, isA<Failure<List<BettercapRun>>>());
      expect(result.errorOrNull?.code, 'unexpected_error');
    });
  });

  group('BettercapHistoryRepository.delete', () {
    test('borra por id', () async {
      final store = FakeBettercapStore();
      final repository = BettercapHistoryRepository(store: store);
      final run = sampleRun();
      await repository.save(SaveBettercapRunQuery(run));

      final result = await repository.delete(DeleteBettercapRunQuery(run.id));

      expect(result, isA<Success<void>>());
      expect(store.runs, isEmpty);
      expect(store.deleteRunCalls, 1);
    });

    test('mapea el fallo de borrado a GenericError', () async {
      final store = FakeBettercapStore()
        ..deleteRunError = StateError('no se pudo');
      final repository = BettercapHistoryRepository(store: store);

      final result = await repository.delete(
        const DeleteBettercapRunQuery('x'),
      );

      expect(result, isA<Failure<void>>());
      expect(result.errorOrNull?.code, 'unexpected_error');
    });
  });
}
