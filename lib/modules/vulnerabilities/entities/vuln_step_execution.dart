import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_result.dart';

/// Resultado interno de ejecutar un paso de detección.
final class VulnStepExecution {
  const VulnStepExecution({
    this.result = VulnScanResult.empty,
    this.summary,
    this.error,
    this.cancelled = false,
    this.timedOut = false,
  });

  final VulnScanResult result;
  final String? summary;
  final String? error;
  final bool cancelled;
  final bool timedOut;
}
