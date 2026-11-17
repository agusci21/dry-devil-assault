import 'dart:async';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/audit_tools/i_audit_tool_installer.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

SoftwareReport reportWith({
  Set<SoftwareToolId> missing = const {},
  String? dumpVersion,
  String? convertVersion,
  List<AuditToolStatus> auditTools = const [],
}) {
  return SoftwareReport([
    for (final id in SoftwareToolId.values)
      SoftwareTool(
        id: id,
        installed: !missing.contains(id),
        version: switch (id) {
          SoftwareToolId.nmap => 'Nmap version 7.95',
          SoftwareToolId.hashcat => '6.2.6',
          SoftwareToolId.hcxdumptool => dumpVersion ?? 'hcxdumptool 7.1.2',
          SoftwareToolId.hcxpcapngtool =>
            convertVersion ?? 'hcxpcapngtool 7.1.2',
          SoftwareToolId.iw => 'iw version 6.7',
          SoftwareToolId.bettercap => 'bettercap 2.32',
          SoftwareToolId.hping3 => 'hping3 version 3.0.0-alpha-1',
          SoftwareToolId.nping => 'Nping version 7.95',
          SoftwareToolId.siege => 'SIEGE 4.1.6',
          SoftwareToolId.slowhttptest => 'slowhttptest version 1.9.0',
          SoftwareToolId.yersinia => 'yersinia 0.8.2',
          SoftwareToolId.arping => 'arping 2.25',
          SoftwareToolId.macof => 'macof (dsniff) 2.4',
          SoftwareToolId.mdk4 => 'mdk4 4.2',
          SoftwareToolId.aireplayNg => 'aireplay-ng 1.7',
        },
      ),
  ], auditTools: auditTools);
}

List<AuditToolStatus> auditToolsWith({Set<AuditToolId> missing = const {}}) {
  return [
    for (final id in AuditToolId.values)
      AuditToolStatus(
        id: id,
        installed: !missing.contains(id),
        version: missing.contains(id) ? null : '${id.label} 1.0',
        executablePath: missing.contains(id)
            ? null
            : '/usr/local/bin/${id.executable}',
      ),
  ];
}

final class FakeSoftwareService implements ISoftwareService {
  CheckSoftwareOutput checkOutput = CheckSoftwareSuccess(reportWith());
  InstallSoftwareOutput installOutput = InstallSoftwareSuccess(reportWith());
  InstallAuditToolsOutput auditInstallOutput = InstallAuditToolsSuccess(
    reportWith(),
  );
  int checkCalls = 0;
  int installCalls = 0;
  int installAuditCalls = 0;
  Completer<CheckSoftwareOutput>? checkCompleter;
  InstallSoftwareInput? lastInstallInput;
  Completer<InstallSoftwareOutput>? installCompleter;
  InstallAuditToolsInput? lastInstallAuditInput;
  Completer<InstallAuditToolsOutput>? auditInstallCompleter;

  @override
  Future<CheckSoftwareOutput> check(CheckSoftwareInput input) async {
    checkCalls++;
    if (checkCompleter != null) return checkCompleter!.future;
    return checkOutput;
  }

  @override
  Future<InstallSoftwareOutput> install(InstallSoftwareInput input) async {
    installCalls++;
    lastInstallInput = input;
    if (installCompleter != null) return installCompleter!.future;
    return installOutput;
  }

  @override
  Future<InstallAuditToolsOutput> installAuditTools(
    InstallAuditToolsInput input,
  ) async {
    installAuditCalls++;
    lastInstallAuditInput = input;
    if (auditInstallCompleter != null) {
      return auditInstallCompleter!.future;
    }
    return auditInstallOutput;
  }
}

final class QueuedSoftwareProcessRunner implements IProcessRunner {
  final Map<String, List<Object>> results = {};
  final List<({String executable, List<String> arguments})> calls = [];

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls.add((executable: executable, arguments: arguments));
    final queue = results[executable];
    if (queue != null && queue.isNotEmpty) {
      final next = queue.removeAt(0);
      if (next is Exception) throw next;
      if (next is Error) throw next;
      return next as CommandResult;
    }
    return const CommandResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    throw UnimplementedError('start is not used by SoftwareRepository');
  }
}

final class FakeAuditToolInstaller implements IAuditToolInstaller {
  Result<List<AuditToolStatus>> checkResult = Success(auditToolsWith());
  Result<List<AuditToolStatus>> installResult = Success(auditToolsWith());
  int checkCalls = 0;
  int installCalls = 0;
  List<AuditToolId>? lastInstallTools;

  @override
  Future<Result<List<AuditToolStatus>>> check() async {
    checkCalls++;
    return checkResult;
  }

  @override
  Future<Result<List<AuditToolStatus>>> install(List<AuditToolId> tools) async {
    installCalls++;
    lastInstallTools = tools;
    return installResult;
  }
}

final class FakeSoftwareRepository implements ISoftwareRepository {
  Result<SoftwareReport> checkResult = Success(reportWith());
  Result<SoftwareReport> installResult = Success(reportWith());
  int checkCalls = 0;
  int installCalls = 0;
  Completer<CheckSoftwareOutput>? checkCompleter;
  InstallSoftwareQuery? lastQuery;

  @override
  Future<Result<SoftwareReport>> check() async {
    checkCalls++;
    return checkResult;
  }

  @override
  Future<Result<SoftwareReport>> install(InstallSoftwareQuery query) async {
    installCalls++;
    lastQuery = query;
    return installResult;
  }
}
