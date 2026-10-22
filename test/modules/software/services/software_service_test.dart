import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';
import 'package:dry_devil/modules/software/services/software/software_service.dart';

import '../software_test_helpers.dart';

void main() {
  test('check maps repository results', () async {
    final repository = FakeSoftwareRepository();
    final service = SoftwareService(repository: repository);
    expect(
      await service.check(const CheckSoftwareInput()),
      isA<CheckSoftwareSuccess>(),
    );
    repository.checkResult = const Failure(GenericError());
    expect(
      await service.check(const CheckSoftwareInput()),
      isA<CheckSoftwareFailed>(),
    );
  });

  test('install maps repository results and packages', () async {
    final repository = FakeSoftwareRepository();
    final service = SoftwareService(repository: repository);
    expect(
      await service.install(const InstallSoftwareInput(['nmap'])),
      isA<InstallSoftwareSuccess>(),
    );
    expect(repository.lastQuery?.packages, ['nmap']);
    repository.installResult = const Failure(GenericError());
    expect(
      await service.install(const InstallSoftwareInput(['nmap'])),
      isA<InstallSoftwareFailed>(),
    );
  });
}
