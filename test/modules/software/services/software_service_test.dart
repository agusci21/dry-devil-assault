import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/entities/router_tool_availability.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/router_admin/i_router_tool_detector.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_output.dart';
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

  test('enriches check and install with optional router tools', () async {
    final detector = FakeRouterToolDetector({
      RouterAuditTool.nuclei: const RouterToolAvailability(installed: true),
      RouterAuditTool.webdriver: const RouterToolAvailability(installed: false),
      RouterAuditTool.hydra: const RouterToolAvailability(installed: true),
    });
    final service = SoftwareService(
      repository: FakeSoftwareRepository(),
      routerToolDetector: detector,
    );

    final check = await service.check(const CheckSoftwareInput());
    expect(check, isA<CheckSoftwareSuccess>());
    final checked = (check as CheckSoftwareSuccess).report.optionalRouterTools;
    expect(checked, hasLength(6));
    expect(checked.first.tool, RouterAuditTool.nuclei);
    expect(checked.first.installed, isTrue);
    expect(
      checked
          .firstWhere((tool) => tool.tool == RouterAuditTool.webdriver)
          .installed,
      isFalse,
    );

    final install = await service.install(const InstallSoftwareInput(['nmap']));
    expect(install, isA<InstallSoftwareSuccess>());
    expect(
      (install as InstallSoftwareSuccess).report.optionalRouterTools,
      hasLength(6),
    );
  });

  test(
    'merges downloadable audit tools and installs the missing ones',
    () async {
      final installer = FakeAuditToolInstaller()
        ..checkResult = Success(
          auditToolsWith(missing: {AuditToolId.nuclei, AuditToolId.wapiti}),
        )
        ..installResult = Success(auditToolsWith());
      final service = SoftwareService(
        repository: FakeSoftwareRepository(),
        auditToolInstaller: installer,
      );

      final checked = await service.check(const CheckSoftwareInput());
      expect(checked, isA<CheckSoftwareSuccess>());
      final report = (checked as CheckSoftwareSuccess).report;
      expect(report.missingAuditTools, hasLength(2));
      expect(report.auditTools, hasLength(AuditToolId.values.length));

      final installed = await service.installAuditTools(
        const InstallAuditToolsInput([AuditToolId.nuclei, AuditToolId.wapiti]),
      );
      expect(installed, isA<InstallAuditToolsSuccess>());
      expect(
        (installed as InstallAuditToolsSuccess).report.auditToolsInstalled,
        isTrue,
      );
      expect(installer.lastInstallTools, [
        AuditToolId.nuclei,
        AuditToolId.wapiti,
      ]);
    },
  );

  test('audit tool check failure keeps the rest of the report', () async {
    final installer = FakeAuditToolInstaller()
      ..checkResult = const Failure(GenericError());
    final service = SoftwareService(
      repository: FakeSoftwareRepository(),
      auditToolInstaller: installer,
    );

    final output = await service.check(const CheckSoftwareInput());
    expect(output, isA<CheckSoftwareSuccess>());
    final report = (output as CheckSoftwareSuccess).report;
    expect(report.auditTools, hasLength(AuditToolId.values.length));
    expect(report.missingAuditTools, hasLength(AuditToolId.values.length));
  });

  test('optional detection failure keeps the base report', () async {
    final detector = FakeRouterToolDetector({})..throwOnDetect = true;
    final service = SoftwareService(
      repository: FakeSoftwareRepository(),
      routerToolDetector: detector,
    );
    final output = await service.check(const CheckSoftwareInput());
    expect(output, isA<CheckSoftwareSuccess>());
    expect(
      (output as CheckSoftwareSuccess).report.optionalRouterTools,
      isEmpty,
    );
  });
}

final class FakeRouterToolDetector implements IRouterToolDetector {
  FakeRouterToolDetector(this.tools);

  final Map<RouterAuditTool, RouterToolAvailability> tools;
  bool throwOnDetect = false;

  @override
  Future<Map<RouterAuditTool, RouterToolAvailability>> detectAll() async {
    if (throwOnDetect) throw StateError('detector failed');
    return tools;
  }
}
