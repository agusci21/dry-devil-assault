import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';

/// Query to start an already-built Nmap command.
final class StartNmapQuery {
  const StartNmapQuery(this.command, {this.inactivityTimeout = Duration.zero});

  final NmapCommand command;

  /// Time without activity the app tolerates before interrupting the scan.
  ///
  /// [Duration.zero] disables the guardrail (default).
  final Duration inactivityTimeout;
}
