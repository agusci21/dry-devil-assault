import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';

/// Resultado de extraer hallazgos del reporte.
sealed class ParseVulnFindingsOutput {
  const ParseVulnFindingsOutput();
}

final class ParseVulnFindingsSuccess extends ParseVulnFindingsOutput {
  const ParseVulnFindingsSuccess(this.findings);

  final List<VulnFinding> findings;
}

final class ParseVulnFindingsFailed extends ParseVulnFindingsOutput {
  const ParseVulnFindingsFailed(this.error);

  final AppError error;
}
