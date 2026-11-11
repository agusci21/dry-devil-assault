import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

/// Result of a headless Nmap run.
sealed class RunNmapScanOutput {
  const RunNmapScanOutput();
}

/// The process started and ran to completion (or was cancelled).
final class RunNmapScanSuccess extends RunNmapScanOutput {
  const RunNmapScanSuccess({
    required this.report,
    required this.record,
    required this.exitCode,
    this.timedOut = false,
  });

  /// Parsed report. `null` when the XML was missing/unreadable, when parsing
  /// failed, or when the run was cancelled.
  final NmapScanReport? report;

  /// Scan record built and handed to the history service.
  final NmapScanRecord record;

  final int exitCode;

  /// Whether the run was interrupted because it exceeded its deadline.
  final bool timedOut;
}

/// The scan could not be started (busy) or failed unexpectedly.
final class RunNmapScanFailed extends RunNmapScanOutput {
  const RunNmapScanFailed(this.error);

  final AppError error;
}
