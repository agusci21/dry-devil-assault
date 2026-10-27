import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_nmap_history_store.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/i_nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/find_all_nmap_scans_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/save_nmap_scan_command.dart';

/// `INmapHistoryRepository` implementation over [INmapHistoryStore].
final class NmapHistoryRepository implements INmapHistoryRepository {
  NmapHistoryRepository({
    required INmapHistoryStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  final INmapHistoryStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<bool>> save(SaveNmapScanCommand command) async {
    try {
      await _store.write(command.record.id, command.record.toMap());
      _logger.info(
        'nmap.history_saved',
        'Escaneo guardado en el historial.',
        data: <String, Object?>{'id': command.record.id},
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'nmap.history_save_failed',
        CouldNotExecute('nmap_history_save_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<NmapScanRecord>>> findAll(
    FindAllNmapScansQuery query,
  ) async {
    try {
      final documents = await _store.readAll();
      final records = <NmapScanRecord>[];
      for (final document in documents) {
        final record = NmapScanRecord.fromMap(document);
        if (record != null) records.add(record);
      }
      records.sort((a, b) => b.finishedAt.compareTo(a.finishedAt));
      return Success(records);
    } catch (error) {
      return _failure(
        'nmap.history_load_failed',
        CouldNotExecute('nmap_history_load_failed', details: '$error'),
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
