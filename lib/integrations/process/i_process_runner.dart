/// Result of running an external process.
final class CommandResult {
  const CommandResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get isSuccess => exitCode == 0;

  /// Standard output with surrounding whitespace removed.
  String get stdoutTrimmed => stdout.trim();

  /// Standard error with surrounding whitespace removed.
  String get stderrTrimmed => stderr.trim();
}

/// A running external process with line-buffered output.
///
/// Used for long-running tools (nmap) whose output must be shown while the
/// process is still running.
abstract class IProcessHandle {
  Stream<String> get stdoutLines;
  Stream<String> get stderrLines;
  Future<int> get exitCode;

  /// Operating-system process id, when the platform exposes one.
  ///
  /// Defaults to `null` so fakes and non-POSIX hosts do not have to provide it.
  int? get pid => null;

  /// Requests graceful termination (SIGINT on Linux).
  ///
  /// `hcxdumptool` and `airodump-ng` flush their capture files and exit on
  /// SIGINT; SIGTERM can leave them running until the app is restarted.
  void interrupt();

  /// Requests process termination (SIGTERM on Linux).
  void kill();

  /// Forces immediate termination (SIGKILL on Linux).
  ///
  /// Defaults to a no-op so fakes and hosts without SIGKILL do not have to
  /// provide it.
  void forceKill() {}

  /// Suspends the process with SIGSTOP. No-op if it already finished.
  ///
  /// SIGSTOP/SIGCONT are POSIX signals (Linux/macOS). They do not apply on
  /// Windows, where the handle degrades to a silent no-op instead of throwing.
  /// Repeated calls without an intervening [resume] are also a no-op.
  void pause();

  /// Resumes the process with SIGCONT. No-op if not paused or finished.
  ///
  /// Like [pause], this is POSIX-only; unsupported hosts ignore it.
  void resume();
}

/// Runs external command-line tools (nmap, hcxtools, aircrack-ng, …).
///
/// The app runs as `root` on the target device, so no privilege escalation is
/// performed here — see `docs/adr/0003-privilege-model-root.md`.
abstract class IProcessRunner {
  /// Runs a command to completion and buffers its whole output.
  Future<CommandResult> run(String executable, List<String> arguments);

  /// Starts a command and exposes its output as it is produced.
  Future<IProcessHandle> start(String executable, List<String> arguments);
}
