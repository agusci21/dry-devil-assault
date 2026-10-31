import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/read_draft_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/save_draft_query.dart';

import '../entities/bettercap_fixtures.dart';
import 'bettercap_history_test_fakes.dart';

Set<String> _keysOf(Object? value) {
  final keys = <String>{};
  if (value is Map) {
    for (final entry in value.entries) {
      keys.add(entry.key.toString().toLowerCase());
      keys.addAll(_keysOf(entry.value));
    }
  } else if (value is List) {
    for (final item in value) {
      keys.addAll(_keysOf(item));
    }
  }
  return keys;
}

void main() {
  group('BettercapSettingsRepository.saveDraft', () {
    test('persiste el plan saneado y omite datos sensibles', () async {
      final store = FakeBettercapStore();
      final repository = BettercapSettingsRepository(store: store);

      final result = await repository.saveDraft(
        SaveBettercapDraftQuery(testDraft()),
      );

      expect(result, isA<Success<void>>());
      expect(store.writeSettingsCalls, 1);
      final document = store.settings;
      expect(document, isNotNull);
      expect(document?['schema_version'], 1);
      expect(document?['interface_name'], 'eth0');

      final keys = _keysOf(document);
      for (final blocked in [
        'labmode',
        'consent',
        'targets',
        'password',
        'username',
      ]) {
        expect(keys, isNot(contains(blocked)));
      }
    });

    test('mapea el fallo del store a GenericError', () async {
      final store = FakeBettercapStore()
        ..writeSettingsError = StateError('hive roto');
      final repository = BettercapSettingsRepository(store: store);

      final result = await repository.saveDraft(
        SaveBettercapDraftQuery(testDraft()),
      );

      expect(result, isA<Failure<void>>());
      expect(result.errorOrNull?.code, 'unexpected_error');
    });
  });

  group('BettercapSettingsRepository.loadDraft', () {
    test('recupera el borrador guardado saneado', () async {
      final store = FakeBettercapStore();
      final repository = BettercapSettingsRepository(store: store);
      await repository.saveDraft(SaveBettercapDraftQuery(testDraft()));

      final result = await repository.loadDraft();

      expect(result, isA<Success<BettercapPlanDraft>>());
      expect(result.valueOrNull, testDraft());
    });

    test('devuelve el default si no hay settings', () async {
      final repository = BettercapSettingsRepository(
        store: FakeBettercapStore(),
      );

      final result = await repository.loadDraft(
        const ReadBettercapDraftQuery(),
      );

      expect(result, isA<Success<BettercapPlanDraft>>());
      expect(result.valueOrNull, const BettercapPlanDraft());
    });

    test('devuelve el default si el documento está corrupto', () async {
      final store = FakeBettercapStore()
        ..settings = <String, dynamic>{
          'schema_version': 99,
          'duration_minutes': 12,
        };
      final repository = BettercapSettingsRepository(store: store);

      final result = await repository.loadDraft();

      expect(result, isA<Success<BettercapPlanDraft>>());
      expect(result.valueOrNull, const BettercapPlanDraft());
    });

    test('mapea el fallo del store a GenericError', () async {
      final store = FakeBettercapStore()
        ..readSettingsError = StateError('hive roto');
      final repository = BettercapSettingsRepository(store: store);

      final result = await repository.loadDraft();

      expect(result, isA<Failure<BettercapPlanDraft>>());
      expect(result.errorOrNull?.code, 'unexpected_error');
    });
  });
}
