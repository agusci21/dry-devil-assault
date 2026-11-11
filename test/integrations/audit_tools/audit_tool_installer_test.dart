import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/audit_tools/audit_tool_installer.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';

final class _ProbeRunner implements IProcessRunner {
  final List<({String executable, List<String> arguments})> calls = [];

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls.add((executable: executable, arguments: arguments));
    if (executable == 'which') {
      if (arguments.first == 'nuclei') {
        return const CommandResult(
          exitCode: 0,
          stdout: '/usr/local/bin/nuclei\n',
          stderr: '',
        );
      }
      if (arguments.first == 'searchsploit') {
        return const CommandResult(
          exitCode: 0,
          stdout: '/usr/local/bin/searchsploit\n',
          stderr: '',
        );
      }
      return const CommandResult(exitCode: 1, stdout: '', stderr: '');
    }
    if (executable == 'nuclei' || executable.endsWith('/nuclei')) {
      return const CommandResult(
        exitCode: 0,
        stdout: 'Nuclei Engine v3.11.1\n',
        stderr: '',
      );
    }
    throw ProcessException(executable, arguments, 'not found');
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    throw UnimplementedError();
  }
}

void main() {
  test('probes installed, missing and PATH-only tools', () async {
    final runner = _ProbeRunner();
    final installer = AuditToolInstaller(
      processRunner: runner,
      binDirectory: '/tmp/dry-devil-test-bin',
    );

    final result = await installer.check();

    final statuses = result.valueOrNull;
    expect(statuses, isNotNull);
    final byId = {for (final status in statuses!) status.id: status};
    expect(byId[AuditToolId.nuclei]!.installed, isTrue);
    expect(byId[AuditToolId.nuclei]!.version, 'Nuclei Engine v3.11.1');
    expect(byId[AuditToolId.searchsploit]!.installed, isTrue);
    expect(byId[AuditToolId.searchsploit]!.version, 'Instalado');
    expect(byId[AuditToolId.naabu]!.installed, isFalse);
  });

  test('install with no tools only rechecks', () async {
    final runner = _ProbeRunner();
    final installer = AuditToolInstaller(
      processRunner: runner,
      binDirectory: '/tmp/dry-devil-test-bin',
    );

    final result = await installer.install(const []);

    expect(result.isSuccess, isTrue);
    expect(runner.calls.any((call) => call.executable == 'apt-get'), isFalse);
  });
}
