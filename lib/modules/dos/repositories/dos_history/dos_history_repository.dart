import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_dos_history_store.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/i_dos_history_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/find_dos_history_query.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/save_dos_run_command.dart';

/// `IDosHistoryRepository` implementation over [IDosHistoryStore].
///
/// Keeps a bounded history (the newest 50 runs) and ignores corrupt documents.
final class DosHistoryRepository implements IDosHistoryRepository {
  DosHistoryRepository({required IDosHistoryStore store, IAppLogger? logger})
    : _store = store,
      _logger = logger ?? const NoopAppLogger();

  static const int maxEntries = 50;

  final IDosHistoryStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<bool>> save(SaveDosRunCommand command) async {
    try {
      await _store.write(command.record.id, command.record.toJson());
      await _applyRetention();
      _logger.info(
        'dos.history_saved',
        'Ejecución DoS guardada en el historial.',
        data: <String, Object?>{'id': command.record.id},
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'dos.history_save_failed',
        CouldNotExecute('dos_history_save_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<DosRunRecord>>> findAll(FindDosHistoryQuery query) async {
    try {
      final documents = await _store.readAll();
      final records = _parse(documents)
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
      final limit = query.limit < 1 ? 1 : query.limit;
      if (records.length > limit) {
        return Success(records.sublist(0, limit));
      }
      return Success(records);
    } catch (error) {
      return _failure(
        'dos.history_load_failed',
        CouldNotExecute('dos_history_load_failed', details: '$error'),
      );
    }
  }

  Future<void> _applyRetention() async {
    final documents = await _store.readAll();
    final records = _parse(documents);
    if (records.length <= maxEntries) return;

    records.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final excess = records.skip(maxEntries).map((record) => record.id);
    await _store.delete(excess);
  }

  List<DosRunRecord> _parse(List<Map<String, dynamic>> documents) {
    final records = <DosRunRecord>[];
    for (final document in documents) {
      final record = DosRunRecord.fromJson(document);
      if (record != null) records.add(record);
    }
    return records;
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
