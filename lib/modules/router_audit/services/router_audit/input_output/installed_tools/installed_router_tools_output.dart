import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/entities/router_tool_availability.dart';
import 'package:dry_devil/core/errors/app_error.dart';

/// Salida de la detección de herramientas instaladas.
sealed class InstalledRouterToolsOutput {
  const InstalledRouterToolsOutput();
}

final class InstalledRouterToolsSuccess extends InstalledRouterToolsOutput {
  const InstalledRouterToolsSuccess(this.tools);

  final Map<RouterAuditTool, RouterToolAvailability> tools;
}

final class InstalledRouterToolsFailed extends InstalledRouterToolsOutput {
  const InstalledRouterToolsFailed(this.error);

  final AppError error;
}
