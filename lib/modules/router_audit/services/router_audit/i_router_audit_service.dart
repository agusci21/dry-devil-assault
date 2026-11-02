import 'package:dry_devil/core/entities/router_audit_log_line.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/find_gateway/find_router_gateway_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/find_gateway/find_router_gateway_output.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/installed_tools/installed_router_tools_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/installed_tools/installed_router_tools_output.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/run_tool/run_router_tool_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/run_tool/run_router_tool_output.dart';

/// Contrato de auditoría del panel del gateway por herramientas.
abstract interface class IRouterAuditService {
  /// Detecta el gateway IPv4 por defecto.
  Future<FindRouterGatewayOutput> findGateway(FindRouterGatewayInput input);

  /// Detecta qué herramientas están instaladas en el sistema.
  Future<InstalledRouterToolsOutput> installedTools(
    InstalledRouterToolsInput input,
  );

  /// Ejecuta una herramienta concreta contra el gateway.
  Future<RunRouterToolOutput> runTool(
    RunRouterToolInput input, {
    required void Function(RouterAuditLogLine) onLog,
  });
}
