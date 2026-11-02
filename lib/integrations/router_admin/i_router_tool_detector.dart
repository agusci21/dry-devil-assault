import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/entities/router_tool_availability.dart';

/// Detecta qué herramientas de auditoría están instaladas en el sistema.
abstract interface class IRouterToolDetector {
  /// Devuelve la disponibilidad de todas las [RouterAuditTool].
  Future<Map<RouterAuditTool, RouterToolAvailability>> detectAll();
}
