import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Construye los argumentos de detección de vulnerabilidades.
///
/// La validación ocurre aquí, antes de arrancar cualquier proceso. Los
/// argumentos se pasan como lista a `Process.start`, nunca por una shell.
abstract interface class IVulnCommandBuilder {
  /// Argumentos para `nmap` (incluido el objetivo) según [tool].
  ///
  /// OpenVAS no se ejecuta desde este módulo: devuelve
  /// `Failure(InvalidOperation('openvas_not_configured'))`.
  Result<List<String>> buildDetection(
    VulnDetectionTool tool,
    VulnTarget target,
  );
}
