import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';

/// Handle vivo de un proceso de detección o explotación.
///
/// El repositorio mapea el proceso de la integración a este valor de dominio
/// para que el cubit no importe `dart:io` ni la abstracción de procesos.
///
/// Hay dos formas de entrega de resultados:
/// - Nmap y Metasploit escriben un reporte y lo publican en [reportXml]; el
///   servicio lo parsea al terminar.
/// - OpenVAS no produce XML local: el runner consulta el bridge y publica los
///   hallazgos ya mapeados en [preParsedFindings], con [progress] como señal
///   opcional de avance entre 0 y 1.
final class VulnRunSession {
  const VulnRunSession({
    required this.stdoutLines,
    required this.stderrLines,
    required this.exitCode,
    required this.stop,
    required this.reportXml,
    this.preParsedFindings,
    this.progress,
  });

  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;
  final void Function() stop;

  /// XML escrito por `nmap -oX`, leído y borrado por el repositorio cuando el
  /// proceso termina. `null` si el archivo temporal faltaba, no era legible o
  /// superaba el límite de memoria.
  ///
  /// OpenVAS deja esta fuente en `null` y usa [preParsedFindings].
  final Future<String?> reportXml;

  /// Hallazgos ya mapeados por un runner que no produce XML (OpenVAS).
  ///
  /// `null` cuando la sesión usa [reportXml].
  final Future<List<VulnFinding>>? preParsedFindings;

  /// Progreso opcional entre 0 y 1 para sesiones que consultan un servicio
  /// remoto (OpenVAS). `null` cuando el avance se deduce de las líneas de log.
  final Stream<double>? progress;
}
