import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';

/// Nmap use cases.
abstract class INmapService {
  Future<CheckNmapPrivilegeOutput> checkPrivilege(
    CheckNmapPrivilegeInput input,
  );

  Future<StartNmapScanOutput> start(StartNmapScanInput input);
}
