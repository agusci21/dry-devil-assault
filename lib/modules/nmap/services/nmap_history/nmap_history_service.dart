import 'package:dry_devil/modules/nmap/repositories/nmap_history/i_nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/find_all_nmap_scans_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/query/save_nmap_scan_command.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_output.dart';

/// `INmapHistoryService` implementation.
final class NmapHistoryService implements INmapHistoryService {
  NmapHistoryService({required INmapHistoryRepository repository})
    : _repository = repository;

  final INmapHistoryRepository _repository;

  @override
  Future<SaveNmapScanOutput> save(SaveNmapScanInput input) async {
    final result = await _repository.save(SaveNmapScanCommand(input.record));
    return result.fold(
      onSuccess: (_) => const SaveNmapScanSuccess(),
      onFailure: SaveNmapScanFailed.new,
    );
  }

  @override
  Future<GetNmapHistoryOutput> load(GetNmapHistoryInput input) async {
    final result = await _repository.findAll(const FindAllNmapScansQuery());
    return result.fold(
      onSuccess: GetNmapHistorySuccess.new,
      onFailure: GetNmapHistoryFailed.new,
    );
  }
}
