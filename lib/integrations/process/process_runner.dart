import 'dart:io';

import 'package:dry_devil/integrations/process/i_process_runner.dart';

/// Signature of the underlying process executor. Kept injectable so tests can
/// substitute a fake instead of spawning real processes.
typedef ProcessRun = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// `IProcessRunner` implementation backed by `dart:io` `Process.run`.
final class ProcessRunner implements IProcessRunner {
  ProcessRunner({ProcessRun? processRun})
    : _processRun = processRun ?? Process.run;

  final ProcessRun _processRun;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    final result = await _processRun(executable, arguments);
    return CommandResult(
      exitCode: result.exitCode,
      stdout: _asString(result.stdout),
      stderr: _asString(result.stderr),
    );
  }

  String _asString(dynamic output) {
    if (output == null) return '';
    if (output is String) return output;
    return output.toString();
  }
}
