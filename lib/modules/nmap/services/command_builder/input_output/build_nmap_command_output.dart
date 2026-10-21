import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';

/// Result of building the Nmap command preview.
sealed class BuildNmapCommandOutput {
  const BuildNmapCommandOutput();
}

final class BuildNmapCommandSuccess extends BuildNmapCommandOutput {
  const BuildNmapCommandSuccess(this.command);

  final NmapCommand command;
}

final class BuildNmapCommandFailed extends BuildNmapCommandOutput {
  const BuildNmapCommandFailed(this.error);

  final AppError error;
}
