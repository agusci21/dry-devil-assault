import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/integrations/process/i_process_runner.dart';

/// Signature of the underlying buffer-all executor. Kept injectable so tests
/// can substitute a fake instead of spawning real processes.
typedef ProcessRun = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Signature of the underlying streaming executor.
typedef ProcessStart = Future<IProcessHandle> Function(
  String executable,
  List<String> arguments,
);

/// `IProcessRunner` implementation backed by `dart:io`.
final class ProcessRunner implements IProcessRunner {
  ProcessRunner({
    ProcessRun? processRun,
    ProcessStart? processStart,
    this.workingDirectory = '/',
  }) : _processRun = processRun ?? _defaultProcessRun(workingDirectory),
       _processStart = processStart ?? _defaultProcessStart(workingDirectory);

  /// Every external process starts in this directory. A deleted inherited cwd
  /// makes shell scripts fail with `getcwd() failed`, so `/` is the safe
  /// default.
  final String workingDirectory;

  final ProcessRun _processRun;
  final ProcessStart _processStart;

  static ProcessRun _defaultProcessRun(String workingDirectory) =>
      (executable, arguments) => Process.run(
        executable,
        arguments,
        workingDirectory: workingDirectory,
      );

  static ProcessStart _defaultProcessStart(String workingDirectory) =>
      (executable, arguments) async {
        final process = await Process.start(
          executable,
          arguments,
          workingDirectory: workingDirectory,
        );
        return _DartProcessHandle(process);
      };

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    final result = await _processRun(executable, arguments);
    return CommandResult(
      exitCode: result.exitCode,
      stdout: _asString(result.stdout),
      stderr: _asString(result.stderr),
    );
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    return _processStart(executable, arguments);
  }

  String _asString(dynamic output) {
    if (output == null) return '';
    if (output is String) return output;
    return output.toString();
  }
}

/// Adapter from `dart:io` [Process] to the injectable [IProcessHandle].
final class _DartProcessHandle implements IProcessHandle {
  _DartProcessHandle(this._process);

  final Process _process;

  @override
  late final Stream<String> stdoutLines = _process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter());

  @override
  late final Stream<String> stderrLines = _process.stderr
      .transform(utf8.decoder)
      .transform(const LineSplitter());

  bool _finished = false;

  @override
  late final Future<int> exitCode = _process.exitCode.then((code) {
    _finished = true;
    return code;
  });

  @override
  void interrupt() {
    _process.kill(ProcessSignal.sigint);
    // Some aircrack-ng builds keep running after SIGTERM; SIGINT normally
    // finalizes the pcap, and this fallback guarantees the app never hangs.
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (!_finished) _process.kill(ProcessSignal.sigkill);
    });
  }

  @override
  void kill() => _process.kill();
}
