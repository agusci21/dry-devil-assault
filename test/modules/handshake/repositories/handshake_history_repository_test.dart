import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/save_handshake_capture_command.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';

import '../handshake_test_helpers.dart';

final class FakeHandshakeStore implements IHandshakeHistoryStore {
  final Map<String, Map<String, dynamic>> documents = {};
  Object? error;

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    if (error != null) throw error!;
    documents[key] = value;
  }

  @override
  Future<List<Map<String, dynamic>>> readAll() async {
    if (error != null) throw error!;
    return documents.values.toList();
  }
}

HandshakeRecord record(String id, DateTime finishedAt) => HandshakeRecord(
  id: id,
  interfaceName: 'wlan1',
  outcome: HandshakeOutcome.completed,
  passive: true,
  startedAt: finishedAt.subtract(const Duration(minutes: 1)),
  finishedAt: finishedAt,
  duration: const Duration(minutes: 1),
);

void main() {
  test('saves and loads records sorted newest first', () async {
    final store = FakeHandshakeStore();
    final repository = HandshakeHistoryRepository(store: store);
    final first = record('1', DateTime.utc(2026, 1, 1));
    final second = record('2', DateTime.utc(2026, 1, 2));
    expect(
      (await repository.save(SaveHandshakeCaptureCommand(first))).isSuccess,
      isTrue,
    );
    expect(
      (await repository.save(SaveHandshakeCaptureCommand(second))).isSuccess,
      isTrue,
    );
    store.documents['broken'] = {'id': 'broken'};
    final loaded = await repository.findAll(
      const FindAllHandshakeCapturesQuery(),
    );
    expect(loaded.valueOrNull!.map((item) => item.id), ['2', '1']);
  });

  test('maps save and load failures', () async {
    final store = FakeHandshakeStore()..error = StateError('boom');
    final repository = HandshakeHistoryRepository(store: store);
    expect(
      (await repository.save(
        SaveHandshakeCaptureCommand(record('1', DateTime.utc(2026))),
      )).errorOrNull?.code,
      'handshake_history_save_failed',
    );
    expect(
      (await repository.findAll(
        const FindAllHandshakeCapturesQuery(),
      )).errorOrNull?.code,
      'handshake_history_load_failed',
    );
  });

  test('service maps repository outputs', () async {
    final repository = FakeHandshakeHistoryRepository();
    final service = HandshakeHistoryService(repository: repository);
    expect(
      (await service.save(
        SaveHandshakeCaptureInput(record('1', DateTime.utc(2026))),
      )).runtimeType,
      SaveHandshakeCaptureSuccess,
    );
    expect(
      (await service.load(const GetHandshakeHistoryInput())).runtimeType,
      GetHandshakeHistorySuccess,
    );

    repository.saveResult = const Failure(GenericError());
    repository.loadResult = const Failure(GenericError());
    expect(
      (await service.save(
        SaveHandshakeCaptureInput(record('1', DateTime.utc(2026))),
      )).runtimeType,
      SaveHandshakeCaptureFailed,
    );
    expect(
      (await service.load(const GetHandshakeHistoryInput())).runtimeType,
      GetHandshakeHistoryFailed,
    );
  });
}
