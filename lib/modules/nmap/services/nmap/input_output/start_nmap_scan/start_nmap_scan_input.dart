import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';

/// Input to start an already-built Nmap command.
final class StartNmapScanInput {
  const StartNmapScanInput(this.command);

  final NmapCommand command;
}
