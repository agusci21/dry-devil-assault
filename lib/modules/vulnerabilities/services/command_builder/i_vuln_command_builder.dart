import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_command_spec.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Construye los argumentos de detección de vulnerabilidades.
///
/// La validación ocurre aquí, antes de arrancar cualquier proceso. Los
/// argumentos se pasan como lista a `Process.start`, nunca por una shell.
abstract interface class IVulnCommandBuilder {
  /// Argumentos de un paso del plan.
  ///
  /// [outputPath] lo crea el runner para las herramientas que escriben reporte
  /// (Nmap, Nikto, Wapiti). [webUrl] permite ejecutar Nikto/Wapiti contra una
  /// página concreta.
  Result<VulnCommandSpec> buildStep(
    VulnDetectionTool tool,
    VulnTarget target, {
    required VulnScanContext context,
    String? outputPath,
    String? webUrl,
  });

  /// Argumentos históricos de Nmap para el flujo XML anterior.
  Result<List<String>> buildDetection(
    VulnDetectionTool tool,
    VulnTarget target,
  );
}
