import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_record.dart';

/// Input para persistir una corrida de vulnerabilidades terminada.
final class SaveVulnScanInput {
  const SaveVulnScanInput(this.record);

  final VulnScanRecord record;
}
