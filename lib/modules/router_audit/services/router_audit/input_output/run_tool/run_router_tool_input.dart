import 'package:dry_devil/core/entities/router_audit_tool.dart';

/// Entrada para ejecutar una herramienta de auditoría concreta.
final class RunRouterToolInput {
  const RunRouterToolInput({
    required this.gateway,
    required this.tool,
    this.dictionary = const [],
  });

  final String gateway;
  final RouterAuditTool tool;
  final List<String> dictionary;
}
