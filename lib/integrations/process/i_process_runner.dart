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
}

/// Runs external command-line tools (nmap, hcxtools, aircrack-ng, …).
///
/// The app runs as `root` on the target device, so no privilege escalation is
/// performed here — see `docs/adr/0003-privilege-model.md`.
abstract class IProcessRunner {
  Future<CommandResult> run(String executable, List<String> arguments);
}
