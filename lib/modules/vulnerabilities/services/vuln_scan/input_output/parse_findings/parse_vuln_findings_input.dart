import 'package:dry_devil/modules/vulnerabilities/entities/vuln_run_session.dart';

/// Input para extraer los hallazgos del reporte de una corrida.
final class ParseVulnFindingsInput {
  const ParseVulnFindingsInput(this.session);

  final VulnRunSession session;
}
