import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/find_all_nmap_scans_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/save_nmap_scan_command.dart';

/// Persistence contract for nmap scan history.
abstract interface class INmapHistoryRepository {
  Future<Result<bool>> save(SaveNmapScanCommand command);

  Future<Result<List<NmapScanRecord>>> findAll(FindAllNmapScansQuery query);
}
