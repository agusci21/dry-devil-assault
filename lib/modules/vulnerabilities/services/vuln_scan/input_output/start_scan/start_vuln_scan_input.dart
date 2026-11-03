import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Input para iniciar una detección.
final class StartVulnScanInput {
  const StartVulnScanInput({required this.tool, required this.target});

  final VulnDetectionTool tool;
  final VulnTarget target;
}
