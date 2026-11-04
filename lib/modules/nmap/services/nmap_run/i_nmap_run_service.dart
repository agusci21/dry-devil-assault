import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_output.dart';

/// Headless Nmap execution shared by the UI and the control server.
abstract interface class INmapRunService {
  /// Whether a scan is currently running or being finalized.
  bool get isRunning;

  /// Runs [input] to completion, parses the XML report and persists the record.
  Future<RunNmapScanOutput> run(RunNmapScanInput input);

  /// Stops the active process, if any.
  void cancel();
}
