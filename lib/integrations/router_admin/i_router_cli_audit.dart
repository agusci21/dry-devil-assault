import 'package:dry_devil/core/entities/router_audit_log_line.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';

/// Solicitud de ejecución de una herramienta CLI de auditoría.
final class RouterCliAuditRequest {
  const RouterCliAuditRequest({
    required this.tool,
    required this.gateway,
    this.ports = const [80, 8080, 443, 8443],
    this.timeout = const Duration(seconds: 180),
  });

  final RouterAuditTool tool;
  final String gateway;
  final List<int> ports;
  final Duration timeout;
}

/// Severidad normalizada de un hallazgo CLI.
enum RouterCliSeverity { info, warning, critical }

/// Hallazgo producido por una herramienta CLI.
final class RouterCliAuditFinding {
  const RouterCliAuditFinding({
    required this.title,
    required this.detail,
    required this.severity,
  });

  final String title;
  final String detail;
  final RouterCliSeverity severity;
}

/// Resultado de ejecutar una herramienta CLI.
final class RouterCliAuditOutcome {
  const RouterCliAuditOutcome({
    required this.conclusive,
    required this.findings,
    required this.summary,
    this.timedOut = false,
    this.exitCode,
    this.error,
  });

  /// La herramienta obtuvo acceso o una conclusión definitiva.
  final bool conclusive;

  final List<RouterCliAuditFinding> findings;
  final String summary;
  final bool timedOut;
  final int? exitCode;

  /// Error de dominio (`router_tool_not_supported`, `router_tool_failed`, …).
  final String? error;
}

/// Ejecuta herramientas CLI de auditoría (`nmap`, `nuclei`).
abstract interface class IRouterCliAudit {
  /// Corre [request] emitiendo cada línea saneada a [onLine].
  Future<RouterCliAuditOutcome> run(
    RouterCliAuditRequest request, {
    required void Function(RouterAuditLogLine) onLine,
  });
}
