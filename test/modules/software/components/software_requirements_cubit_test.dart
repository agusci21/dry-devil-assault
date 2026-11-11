import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_state.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

import '../software_test_helpers.dart';

void main() {
  test('loads the report and maps failures', () async {
    final service = FakeSoftwareService();
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.state, isA<SoftwareRequirementsLoaded>());
    expect(
      (cubit.state as SoftwareRequirementsLoaded).report.allInstalled,
      isTrue,
    );

    service.checkOutput = const CheckSoftwareFailed(GenericError());
    await cubit.load();
    expect(cubit.state, isA<SoftwareRequirementsFailed>());
  });

  test('installs only when something is missing', () async {
    final service = FakeSoftwareService();
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await cubit.install();
    expect(service.installCalls, 0);

    service.checkOutput = CheckSoftwareSuccess(
      reportWith(missing: {SoftwareToolId.nmap, SoftwareToolId.hcxpcapngtool}),
    );
    await cubit.load();
    await cubit.install();
    expect(service.installCalls, 1);
    expect(service.lastInstallInput?.packages, ['nmap']);
    final state = cubit.state as SoftwareRequirementsLoaded;
    expect(state.installing, isFalse);
    expect(state.message, contains('correctamente'));
  });

  test('reports a partial install and an install error', () async {
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(
        reportWith(missing: {SoftwareToolId.hashcat}),
      )
      ..installOutput = InstallSoftwareSuccess(
        reportWith(missing: {SoftwareToolId.hashcat}),
      );
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await cubit.load();
    await cubit.install();
    expect(
      (cubit.state as SoftwareRequirementsLoaded).message,
      contains('aún faltan'),
    );

    service.installOutput = const InstallSoftwareFailed(GenericError());
    await cubit.install();
    final failed = cubit.state as SoftwareRequirementsLoaded;
    expect(failed.installing, isFalse);
    expect(failed.installError, isNotNull);
  });

  test('does not start a second install while one is running', () async {
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(
        reportWith(missing: {SoftwareToolId.nmap}),
      )
      ..installCompleter = Completer<InstallSoftwareOutput>();
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await cubit.load();
    final first = cubit.install();
    await pumpEventQueue();
    expect((cubit.state as SoftwareRequirementsLoaded).installing, isTrue);
    await cubit.install();
    expect(service.installCalls, 1);
    service.installCompleter!.complete(InstallSoftwareSuccess(reportWith()));
    await first;
  });

  test('installs missing audit tools and reports progress', () async {
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(
        reportWith(
          auditTools: auditToolsWith(
            missing: {AuditToolId.nuclei, AuditToolId.naabu},
          ),
        ),
      )
      ..auditInstallOutput = InstallAuditToolsSuccess(reportWith());
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.installAuditTool(AuditToolId.nuclei);

    expect(service.installAuditCalls, 1);
    expect(service.lastInstallAuditInput?.tools, [AuditToolId.nuclei]);
    final state = cubit.state as SoftwareRequirementsLoaded;
    expect(state.installingAudit, isFalse);
    expect(state.installingAuditTool, isNull);
    expect(state.message, contains('Nuclei instalada correctamente'));
    expect(state.auditInstallError, isNull);
  });

  test('installs one audit tool at a time and marks the active one', () async {
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(
        reportWith(
          auditTools: auditToolsWith(
            missing: {AuditToolId.nuclei, AuditToolId.naabu},
          ),
        ),
      )
      ..auditInstallCompleter = Completer<InstallAuditToolsOutput>();
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await cubit.load();

    final first = cubit.installAuditTool(AuditToolId.nuclei);
    await pumpEventQueue();
    final installing = cubit.state as SoftwareRequirementsLoaded;
    expect(installing.installingAuditTool, AuditToolId.nuclei);
    expect(installing.installingAudit, isTrue);

    await cubit.installAuditTool(AuditToolId.naabu);
    expect(service.installAuditCalls, 1);

    service.auditInstallCompleter!.complete(
      InstallAuditToolsSuccess(reportWith(auditTools: auditToolsWith())),
    );
    await first;
    final done = cubit.state as SoftwareRequirementsLoaded;
    expect(done.installingAuditTool, isNull);
    expect(done.installingAudit, isFalse);
  });

  test(
    'audit tool install failure keeps the report and exposes the error',
    () async {
      final service = FakeSoftwareService()
        ..checkOutput = CheckSoftwareSuccess(
          reportWith(auditTools: auditToolsWith(missing: {AuditToolId.nuclei})),
        )
        ..auditInstallOutput = const InstallAuditToolsFailed(GenericError());
      final cubit = SoftwareRequirementsCubit(service: service);
      addTearDown(cubit.close);
      await cubit.load();

      await cubit.installAuditTool(AuditToolId.nuclei);

      final state = cubit.state as SoftwareRequirementsLoaded;
      expect(state.installingAudit, isFalse);
      expect(state.installingAuditTool, isNull);
      expect(state.auditInstallError, isNotNull);
    },
  );

  test('state copyWith and equality', () {
    final report = reportWith(missing: {SoftwareToolId.nmap});
    final loaded = SoftwareRequirementsLoaded(report);
    expect(loaded.copyWith(installing: true).installing, isTrue);
    expect(
      loaded.copyWith(installError: const GenericError()).installError,
      isNotNull,
    );
    expect(loaded.copyWith(message: 'ok').message, 'ok');
    expect(loaded, SoftwareRequirementsLoaded(report));
    expect(loaded, isNot(SoftwareRequirementsLoaded(reportWith())));
    const failure = GenericError();
    expect(
      SoftwareRequirementsFailed(failure),
      SoftwareRequirementsFailed(failure),
    );
    expect(SoftwareRequirementsInitial(), SoftwareRequirementsInitial());
    expect(SoftwareRequirementsLoading(), SoftwareRequirementsLoading());
  });
}
