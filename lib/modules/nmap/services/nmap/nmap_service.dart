import 'package:dry_devil/modules/nmap/repositories/nmap/i_nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/privilege_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/start_nmap_query.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';

/// `INmapService` implementation.
final class NmapService implements INmapService {
  NmapService({required INmapRepository repository}) : _repository = repository;

  final INmapRepository _repository;

  @override
  Future<CheckNmapPrivilegeOutput> checkPrivilege(
    CheckNmapPrivilegeInput input,
  ) async {
    final result = await _repository.isRoot(const PrivilegeQuery());
    return result.fold(
      onSuccess: CheckNmapPrivilegeSuccess.new,
      onFailure: CheckNmapPrivilegeFailed.new,
    );
  }

  @override
  Future<StartNmapScanOutput> start(StartNmapScanInput input) async {
    final result = await _repository.start(
      StartNmapQuery(input.command, inactivityTimeout: input.inactivityTimeout),
    );
    return result.fold(
      onSuccess: StartNmapScanSuccess.new,
      onFailure: StartNmapScanFailed.new,
    );
  }
}
