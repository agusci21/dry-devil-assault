import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';

/// Input for a headless Nmap run.
final class RunNmapScanInput {
  const RunNmapScanInput({
    required this.command,
    this.origin = 'local',
    this.onLine,
    this.timeout = Duration.zero,
  });

  /// Fully-built command to execute.
  final NmapCommand command;

  /// Who requested the scan (`local` for the kiosk, `remote` for the control
  /// API). Kept for logging/history integrations that need the provenance.
  final String origin;

  /// Receives every stdout/stderr line as it is produced.
  final void Function(String line)? onLine;

  /// Maximum time without output before the scan is interrupted.
  ///
  /// [Duration.zero] disables the watchdog (default).
  final Duration timeout;
}
