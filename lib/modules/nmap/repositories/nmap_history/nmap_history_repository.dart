import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_nmap_history_store.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/i_nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/find_all_nmap_scans_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/save_nmap_scan_command.dart';

/// `INmapHistoryRepository` implementation over [INmapHistoryStore].
final class NmapHistoryRepository implements INmapHistoryRepository {
  NmapHistoryRepository({required INmapHistoryStore store}) : _store = store;

  final INmapHistoryStore _store;

  @override
  Future<Result<bool>> save(SaveNmapScanCommand command) async {
    try {
      await _store.write(command.record.id, command.record.toMap());
      return const Success(true);
    } catch (error) {
      return Failure(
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
      return Failure(
        CouldNotExecute('nmap_history_load_failed', details: '$error'),
      );
    }
  }
}
