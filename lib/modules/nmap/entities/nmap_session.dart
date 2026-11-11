/// Default [NmapSession.interrupt] for sessions built without a handle.
void _noopInterrupt() {}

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
    required this.reportXml,
    this.interrupt = _noopInterrupt,
  });

  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;

  /// Forced termination of the process.
  final void Function() stop;

  /// Graceful interruption (SIGINT) so nmap can flush the partial `-oX` report.
  final void Function() interrupt;

  /// XML report written by `nmap -oX`, read and deleted after the process
  /// exits. `null` when the scratch file was missing, unreadable or too large.
  final Future<String?> reportXml;
}
