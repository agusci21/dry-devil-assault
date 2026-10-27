import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/save_handshake_capture_command.dart';

/// `IHandshakeHistoryRepository` implementation over [IHandshakeHistoryStore].
final class HandshakeHistoryRepository implements IHandshakeHistoryRepository {
  HandshakeHistoryRepository({
    required IHandshakeHistoryStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  final IHandshakeHistoryStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<bool>> save(SaveHandshakeCaptureCommand command) async {
    try {
      await _store.write(command.record.id, command.record.toMap());
      _logger.info(
        'handshake.history_saved',
        'Captura guardada en el historial.',
        data: <String, Object?>{'id': command.record.id},
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'handshake.history_save_failed',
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
      return _failure(
        'handshake.history_load_failed',
        CouldNotExecute('handshake_history_load_failed', details: '$error'),
      );
    }
  }

  Failure<T> _failure<T>(String event, AppError error) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code},
    );
    return Failure<T>(error);
  }
}
