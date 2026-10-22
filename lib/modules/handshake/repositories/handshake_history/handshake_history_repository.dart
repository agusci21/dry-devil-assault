import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/save_handshake_capture_command.dart';

/// `IHandshakeHistoryRepository` implementation over [IHandshakeHistoryStore].
final class HandshakeHistoryRepository implements IHandshakeHistoryRepository {
  HandshakeHistoryRepository({required IHandshakeHistoryStore store})
    : _store = store;

  final IHandshakeHistoryStore _store;

  @override
  Future<Result<bool>> save(SaveHandshakeCaptureCommand command) async {
    try {
      await _store.write(command.record.id, command.record.toMap());
      return const Success(true);
    } catch (error) {
      return Failure(
        CouldNotExecute('handshake_history_save_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<HandshakeRecord>>> findAll(
    FindAllHandshakeCapturesQuery query,
  ) async {
    try {
      final documents = await _store.readAll();
      final records = <HandshakeRecord>[];
      for (final document in documents) {
        final record = HandshakeRecord.fromMap(document);
        if (record != null) records.add(record);
      }
      records.sort((a, b) => b.finishedAt.compareTo(a.finishedAt));
      return Success(records);
    } catch (error) {
      return Failure(
        CouldNotExecute('handshake_history_load_failed', details: '$error'),
      );
    }
  }
}
