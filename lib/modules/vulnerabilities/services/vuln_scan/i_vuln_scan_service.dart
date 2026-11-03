import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/detect_tools/detect_tools_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/detect_tools/detect_tools_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_output.dart';

/// Casos de uso de detección de vulnerabilidades.
abstract interface class IVulnScanService {
  /// Detecta qué herramientas de detección están disponibles.
  ///
  /// El input es opcional para permitir `detectTools()` sin argumentos.
  Future<DetectToolsOutput> detectTools([
    DetectToolsInput input = const DetectToolsInput(),
  ]);

  /// Valida el objetivo, arma los argumentos y arranca la detección.
  Future<StartVulnScanOutput> start(StartVulnScanInput input);

  /// Lee el reporte XML de la corrida y extrae los hallazgos.
  Future<ParseVulnFindingsOutput> findings(ParseVulnFindingsInput input);
}
