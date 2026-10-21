/// Live handle of a running nmap process.
///
/// The repository maps the integration-level process handle into this domain
/// value so the cubit never imports `dart:io` or the process abstraction.
final class NmapSession {
  const NmapSession({
    required this.stdoutLines,
    required this.stderrLines,
    required this.exitCode,
    required this.stop,
  });

  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;
  final void Function() stop;
}
