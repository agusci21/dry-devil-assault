import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_run_recorder.dart';

import 'bettercap_history_test_fakes.dart';

void main() {
  group('BettercapRunRecorder', () {
    test('registra una sola vez por id aunque se repita', () async {
      final store = FakeBettercapStore();
      final recorder = BettercapRunRecorder(
        repository: BettercapHistoryRepository(store: store),
      );
      final run = sampleRun();

      final first = await recorder.record(run);
      final second = await recorder.record(run);

      expect(first, isA<Success<void>>());
      expect(second, isA<Success<void>>());
      expect(store.writeRunCalls, 1);
      expect(store.runs, hasLength(1));
    });

    test('registra ejecuciones distintas', () async {
      final store = FakeBettercapStore();
      final recorder = BettercapRunRecorder(
        repository: BettercapHistoryRepository(store: store),
      );

      await recorder.record(sampleRun(id: 'a'));
      await recorder.record(sampleRun(id: 'b'));

      expect(store.writeRunCalls, 2);
      expect(store.runs, hasLength(2));
    });

    test(
      'libera el id si la persistencia falla para permitir reintento',
      () async {
        final store = FakeBettercapStore()..writeRunError = StateError('hive');
        final recorder = BettercapRunRecorder(
          repository: BettercapHistoryRepository(store: store),
        );
        final run = sampleRun();

        final failed = await recorder.record(run);
        store.writeRunError = null;
        final retried = await recorder.record(run);

        expect(failed, isA<Failure<void>>());
        expect(retried, isA<Success<void>>());
        expect(store.writeRunCalls, 2);
        expect(store.runs, hasLength(1));
      },
    );
  });
}
