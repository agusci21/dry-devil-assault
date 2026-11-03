import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Detecta la disponibilidad de las herramientas de detección de
/// vulnerabilidades.
///
/// Sólo consulta el sistema (`which` y la existencia de scripts NSE); nunca
/// arranca un escáner ni modifica configuración del equipo.
abstract interface class IVulnToolProbe {
  /// Estado de la herramienta [tool] indicada.
  Future<VulnToolStatus> probeDetection(VulnDetectionTool tool);

  /// Estado de todas las [VulnDetectionTool], en el orden del enum.
  Future<List<VulnToolStatus>> probeAllDetection();

  /// Estado de la herramienta de explotación [tool] indicada.
  Future<VulnToolStatus> probeExploit(VulnExploitTool tool);

  /// Estado de todas las [VulnExploitTool], en el orden del enum.
  Future<List<VulnToolStatus>> probeAllExploit();
}
