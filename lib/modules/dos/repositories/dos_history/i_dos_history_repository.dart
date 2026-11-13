import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/find_dos_history_query.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/query/save_dos_run_command.dart';

/// Persistence contract for DoS run history.
abstract interface class IDosHistoryRepository {
  Future<Result<bool>> save(SaveDosRunCommand command);

  Future<Result<List<DosRunRecord>>> findAll(FindDosHistoryQuery query);
}
