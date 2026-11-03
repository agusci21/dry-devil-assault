import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_run_session.dart';

/// Resultado de iniciar una detección.
sealed class StartVulnScanOutput {
  const StartVulnScanOutput();
}

final class StartVulnScanSuccess extends StartVulnScanOutput {
  const StartVulnScanSuccess(this.session);

  final VulnRunSession session;
}

final class StartVulnScanFailed extends StartVulnScanOutput {
  const StartVulnScanFailed(this.error);

  final AppError error;
}
