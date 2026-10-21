import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/nmap_service.dart';

import '../nmap_test_helpers.dart';

void main() {
  group('NmapService.checkPrivilege', () {
    test('maps Success to CheckNmapPrivilegeSuccess', () async {
      final repository = FakeNmapRepository()..rootResult = const Success(true);
      final service = NmapService(repository: repository);

      final output = await service.checkPrivilege(
        const CheckNmapPrivilegeInput(),
      );

      expect(output, isA<CheckNmapPrivilegeSuccess>());
      expect((output as CheckNmapPrivilegeSuccess).isRoot, isTrue);
      expect(repository.rootCalls, 1);
    });

    test('maps Failure to CheckNmapPrivilegeFailed', () async {
      final repository = FakeNmapRepository()
        ..rootResult = const Failure(CouldNotExecute('root_failed'));
      final service = NmapService(repository: repository);

      final output = await service.checkPrivilege(
        const CheckNmapPrivilegeInput(),
      );

      expect(output, isA<CheckNmapPrivilegeFailed>());
      expect((output as CheckNmapPrivilegeFailed).error.code, 'root_failed');
    });
  });

  group('NmapService.start', () {
    test('maps Success to StartNmapScanSuccess', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(handle);
      final repository = FakeNmapRepository()..startResult = Success(session);
      final service = NmapService(repository: repository);
      final command = fakeCommand();

      final output = await service.start(StartNmapScanInput(command));

      expect(output, isA<StartNmapScanSuccess>());
      expect((output as StartNmapScanSuccess).session, same(session));
      expect(repository.startCalls, 1);
    });

    test('maps Failure to StartNmapScanFailed', () async {
      final repository = FakeNmapRepository()
        ..startResult = const Failure(CouldNotExecute('start_failed'));
      final service = NmapService(repository: repository);

      final output = await service.start(StartNmapScanInput(fakeCommand()));

      expect(output, isA<StartNmapScanFailed>());
      expect((output as StartNmapScanFailed).error.code, 'start_failed');
    });
  });
}
