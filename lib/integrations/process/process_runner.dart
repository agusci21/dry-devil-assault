import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/integrations/process/i_detached_process_runner.dart';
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
///
/// It also exposes the optional [IDetachedProcessRunner] capability so tools
/// that fork helpers can be signalled as a whole process group.
final class ProcessRunner implements IProcessRunner, IDetachedProcessRunner {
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

  /// Starts the command through `setsid` so it leads a brand-new session.
  ///
  /// The reported pid is the program's pid (no intermediate shell and no
  /// `setsid -w`, which may fork), and its process-group id equals that pid.
  /// That lets [IProcessHandle] signals reach worker children instead of
  /// leaving them orphaned. When `setsid` is missing, it degrades to [start].
  @override
  Future<IProcessHandle> startDetached(
    String executable,
    List<String> arguments,
  ) async {
    try {
      final process = await Process.start('setsid', <String>[
        executable,
        ...arguments,
      ], workingDirectory: workingDirectory);
      return _DartProcessHandle(process, killProcessGroup: true);
    } on ProcessException {
      // util-linux is not installed on this host: keep the old behaviour.
      return _processStart(executable, arguments);
    }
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
  _DartProcessHandle(this._process, {this.killProcessGroup = false});

  final Process _process;

  /// When true the child leads its own process group, so signals are sent to
  /// `-[pid]` to reach its descendants as well.
  final bool killProcessGroup;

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
    _signal(ProcessSignal.sigint);
    // Some aircrack-ng builds keep running after SIGTERM; SIGINT normally
    // finalizes the pcap, and this fallback guarantees the app never hangs.
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (!_finished) _signal(ProcessSignal.sigkill);
    });
  }

  @override
  void kill() => _signal(ProcessSignal.sigterm);

  @override
  void forceKill() => _signal(ProcessSignal.sigkill);

  @override
  void pause() {
    if (_finished || _paused || Platform.isWindows) return;
    _paused = true;
    _signal(ProcessSignal.sigstop);
  }

  @override
  void resume() {
    if (_finished || !_paused || Platform.isWindows) return;
    _paused = false;
    _signal(ProcessSignal.sigcont);
  }

  /// Sends [signal] to the whole process group when detached, or to the child
  /// alone otherwise, swallowing the errors raised when the process is already
  /// gone or the host does not support the signal.
  ///
  /// Group signalling is a best-effort operation. Windows has neither POSIX
  /// process groups nor SIGSTOP/SIGCONT, so it falls back to the plain child
  /// signal, which itself may raise [UnsupportedError]. Signals must never
  /// crash the app: the exit-code stream remains the source of truth.
  void _signal(ProcessSignal signal) {
    if (killProcessGroup && !Platform.isWindows) {
      try {
        if (Process.killPid(-_process.pid, signal)) return;
      } on ProcessException {
        // The group already exited; try the child below.
      } on UnsupportedError {
        // Non-POSIX host: no process-group signalling available.
      } on ArgumentError {
        // Invalid pid or signal on this host.
      }
    }
    try {
      _process.kill(signal);
    } on ProcessException {
      // The child exited between the last check and the signal delivery.
    } on UnsupportedError {
      // Non-POSIX host: no process suspension available, degrade to no-op.
    } on ArgumentError {
      // Invalid signal for this host.
    }
  }
}
