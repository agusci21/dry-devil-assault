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

  /// Wraps a raw [Process] in the production [IProcessHandle] implementation.
  ///
  /// Production handles come from [start]; tests use this entry point to pass
  /// a fake [Process] and observe the signals sent by [IProcessHandle.pause]
  /// and [IProcessHandle.resume] without spawning a real child.
  static IProcessHandle handleFor(Process process) =>
      _DartProcessHandle(process);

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
  int get pid => _process.pid;

  @override
  late final Stream<String> stdoutLines = _process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter());

  @override
  late final Stream<String> stderrLines = _process.stderr
      .transform(utf8.decoder)
      .transform(const LineSplitter());

  bool _finished = false;
  bool _paused = false;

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

  @override
  void forceKill() => _process.kill(ProcessSignal.sigkill);

  @override
  void pause() {
    if (_finished || _paused) return;
    _paused = true;
    _sendSignal(ProcessSignal.sigstop);
  }

  @override
  void resume() {
    if (_finished || !_paused) return;
    _paused = false;
    _sendSignal(ProcessSignal.sigcont);
  }

  /// Sends [signal] to the child, swallowing the errors raised when the
  /// process is already gone or the host does not support the signal.
  ///
  /// SIGSTOP/SIGCONT are POSIX; on Windows `kill` may raise
  /// [UnsupportedError]. Pausing is a best-effort UI action, so it must never
  /// crash the app: the exit-code stream remains the source of truth.
  void _sendSignal(ProcessSignal signal) {
    // SIGSTOP/SIGCONT are POSIX; Windows has no suspend/resume equivalent.
    if (Platform.isWindows) return;
    try {
      _process.kill(signal);
    } on ProcessException {
      // The child exited between the last check and the signal delivery.
    } on UnsupportedError {
      // Non-POSIX host: no process suspension available, degrade to no-op.
    }
  }
}
