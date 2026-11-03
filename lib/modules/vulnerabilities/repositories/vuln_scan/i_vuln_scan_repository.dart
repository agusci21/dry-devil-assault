import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_run_session.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/query/detect_vuln_tools_query.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/query/start_vuln_scan_query.dart';

/// Acceso a los procesos y reportes de detección de vulnerabilidades.
abstract interface class IVulnScanRepository {
  /// Detecta las herramientas instaladas sin arrancar ningún escáner.
  Future<Result<List<VulnToolStatus>>> detectTools(DetectVulnToolsQuery query);

  /// Arranca la herramienta de [query] con [args] ya validados.
  ///
  /// Añade la salida XML temporal (`-oX`) y devuelve el handle vivo.
  Future<Result<VulnRunSession>> start(
    StartVulnScanQuery query,
    List<String> args,
  );

  /// Espera el fin del proceso, lee el XML temporal y lo borra.
  Future<Result<String>> readReport(VulnRunSession session);
}
