/// Live handle of a running DoS process.
///
/// Keeps `IProcessHandle` inside the integration boundary: upper layers only
/// see streams, the exit code and the signals they may send.
final class DosProcessHandle {
  const DosProcessHandle({
    required this.stdoutLines,
    required this.stderrLines,
    required this.exitCode,
    required this.interrupt,
    required this.kill,
    this.forceKill = _noop,
    this.pid,
  });

  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;

  /// Operating-system process id, when available.
  final int? pid;

  /// Requests graceful termination (SIGINT on Linux).
  final void Function() interrupt;

  /// Requests process termination (SIGTERM on Linux).
  final void Function() kill;

  /// Forces immediate termination (SIGKILL on Linux).
  ///
  /// Defaults to a no-op for fakes; production maps the real handle signal.
  final void Function() forceKill;

  static void _noop() {}
}
