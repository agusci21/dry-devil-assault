import 'dart:async';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

SoftwareReport reportWith({
  Set<SoftwareToolId> missing = const {},
  String? dumpVersion,
  String? convertVersion,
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
        },
      ),
  ]);
}

final class FakeSoftwareService implements ISoftwareService {
  CheckSoftwareOutput checkOutput = CheckSoftwareSuccess(reportWith());
  InstallSoftwareOutput installOutput = InstallSoftwareSuccess(reportWith());
  int checkCalls = 0;
  int installCalls = 0;
  Completer<CheckSoftwareOutput>? checkCompleter;
  InstallSoftwareInput? lastInstallInput;
  Completer<InstallSoftwareOutput>? installCompleter;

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
