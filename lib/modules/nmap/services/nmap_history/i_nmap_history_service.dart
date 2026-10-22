import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_output.dart';

/// Application contract for nmap scan history.
abstract interface class INmapHistoryService {
  Future<SaveNmapScanOutput> save(SaveNmapScanInput input);

  Future<GetNmapHistoryOutput> load(GetNmapHistoryInput input);
}
