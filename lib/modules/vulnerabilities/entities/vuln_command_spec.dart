import 'package:equatable/equatable.dart';

/// Formato del reporte que produce una herramienta.
enum VulnReportFormat {
  none,
  nmapXml,
  naabuJsonl,
  nucleiJsonl,
  niktoJson,
  wapitiJson,
}

/// Ejecutable y argumentos de un paso de detección.
final class VulnCommandSpec extends Equatable {
  const VulnCommandSpec({
    required this.executable,
    required this.arguments,
    this.outputFormat = VulnReportFormat.none,
  });

  final String executable;
  final List<String> arguments;
  final VulnReportFormat outputFormat;

  @override
  List<Object?> get props => [executable, arguments, outputFormat];
}
