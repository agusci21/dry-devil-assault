import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Query para iniciar una detección sobre un objetivo ya validado.
final class StartVulnScanQuery {
  const StartVulnScanQuery({required this.tool, required this.target});

  final VulnDetectionTool tool;
  final VulnTarget target;
}
