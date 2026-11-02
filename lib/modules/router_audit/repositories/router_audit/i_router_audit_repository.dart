import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_result.dart';

/// Acceso a la detección de gateway y a la sonda del panel del router.
abstract interface class IRouterAuditRepository {
  /// Gateway IPv4 por defecto del equipo.
  Future<Result<String>> findGateway();

  /// Audita el panel del gateway sin modificar su configuración.
  Future<Result<RouterAuditResult>> audit(
    String gateway, {
    List<String> dictionary = const [],
    RouterAuditTool tool = RouterAuditTool.http,
  });
}
