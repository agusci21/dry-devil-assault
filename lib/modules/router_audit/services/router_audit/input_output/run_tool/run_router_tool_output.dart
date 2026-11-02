import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_result.dart';

/// Salida de ejecutar una herramienta de auditoría.
sealed class RunRouterToolOutput {
  const RunRouterToolOutput();
}

final class RunRouterToolSuccess extends RunRouterToolOutput {
  const RunRouterToolSuccess({
    required this.result,
    required this.summary,
    required this.conclusive,
  });

  final RouterAuditResult? result;
  final String summary;
  final bool conclusive;
}

final class RunRouterToolFailed extends RunRouterToolOutput {
  const RunRouterToolFailed(this.error);

  final AppError error;
}
