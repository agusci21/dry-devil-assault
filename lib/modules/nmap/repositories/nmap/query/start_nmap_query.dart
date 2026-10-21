import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';

/// Query to start an already-built Nmap command.
final class StartNmapQuery {
  const StartNmapQuery(this.command);

  final NmapCommand command;
}
