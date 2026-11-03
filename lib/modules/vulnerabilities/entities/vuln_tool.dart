import 'package:equatable/equatable.dart';

/// Herramienta disponible para el paso de detección.
enum VulnDetectionTool {
  nmapVuln('Nmap NSE vuln'),
  nmapVulners('Nmap vulners'),
  openVas('OpenVAS');

  const VulnDetectionTool(this.label);

  final String label;
}

/// Herramienta disponible para el paso de explotación.
enum VulnExploitTool {
  metasploit('Metasploit'),
  nmapNse('Nmap NSE');

  const VulnExploitTool(this.label);

  final String label;
}

/// Disponibilidad de una herramienta en el equipo.
enum VulnToolState {
  available('Disponible'),
  requiresConfig('Requiere configuración'),
  unavailable('No disponible');

  const VulnToolState(this.label);

  final String label;
}

/// Estado normalizado de una herramienta de detección o explotación.
final class VulnToolStatus extends Equatable {
  const VulnToolStatus({
    required this.id,
    required this.label,
    required this.state,
    this.detail,
    this.executablePath,
  });

  /// Identificador estable (`nmapVulners`, `openVas`, `metasploit`, …).
  final String id;
  final String label;
  final VulnToolState state;

  /// Pista para el operador (instalación, configuración pendiente, error).
  final String? detail;

  /// Ruta del ejecutable detectado, si aplica.
  final String? executablePath;

  bool get isAvailable => state == VulnToolState.available;

  VulnToolStatus copyWith({
    String? id,
    String? label,
    VulnToolState? state,
    String? detail,
    String? executablePath,
  }) {
    return VulnToolStatus(
      id: id ?? this.id,
      label: label ?? this.label,
      state: state ?? this.state,
      detail: detail ?? this.detail,
      executablePath: executablePath ?? this.executablePath,
    );
  }

  @override
  List<Object?> get props => [id, label, state, detail, executablePath];
}
