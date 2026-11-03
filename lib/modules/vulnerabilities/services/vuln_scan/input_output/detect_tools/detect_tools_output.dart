import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Resultado de la detección de herramientas disponibles.
sealed class DetectToolsOutput {
  const DetectToolsOutput();
}

final class DetectToolsSuccess extends DetectToolsOutput {
  const DetectToolsSuccess(this.statuses);

  final List<VulnToolStatus> statuses;
}

final class DetectToolsFailed extends DetectToolsOutput {
  const DetectToolsFailed(this.error);

  final AppError error;
}
