import 'package:equatable/equatable.dart';

/// Herramienta disponible para el paso de detección.
///
/// El orden del enum es el orden recomendado del plan: primero descubrimiento
/// liviano de puertos y webs, después escáneres web, Nmap y por último OpenVAS.
enum VulnDetectionTool {
  naabu('Naabu'),
  webProbe('Descubrir webs'),
  nuclei('Nuclei'),
  nikto('Nikto'),
  wapiti('Wapiti'),
  nmapVuln('Nmap NSE vuln'),
  nmapVulners('Nmap vulners'),
  openVas('OpenVAS');

  const VulnDetectionTool(this.label);

  final String label;
}

/// Metadatos y política de ejecución de cada herramienta de detección.
extension VulnDetectionToolInfo on VulnDetectionTool {
  String get shortLabel => switch (this) {
    VulnDetectionTool.naabu => 'Naabu',
    VulnDetectionTool.webProbe => 'Webs',
    VulnDetectionTool.nuclei => 'Nuclei',
    VulnDetectionTool.nikto => 'Nikto',
    VulnDetectionTool.wapiti => 'Wapiti',
    VulnDetectionTool.nmapVuln => 'Nmap vuln',
    VulnDetectionTool.nmapVulners => 'Nmap vulners',
    VulnDetectionTool.openVas => 'OpenVAS',
  };

  String get description => switch (this) {
    VulnDetectionTool.naabu => 'Descubre puertos abiertos (rápido)',
    VulnDetectionTool.webProbe => 'Detecta HTTP/HTTPS y servidores web',
    VulnDetectionTool.nuclei => 'CVEs, exposiciones y misconfigurations',
    VulnDetectionTool.nikto => 'Servidores web y ficheros peligrosos',
    VulnDetectionTool.wapiti => 'DAST web: SQLi, XSS y similares (más lento)',
    VulnDetectionTool.nmapVuln => 'Scripts NSE de vulnerabilidades',
    VulnDetectionTool.nmapVulners => 'Script NSE vulners',
    VulnDetectionTool.openVas => 'Gestión remota de vulnerabilidades',
  };

  /// Ejecutable principal. `null` para pasos internos (webProbe) o remotos.
  String? get executable => switch (this) {
    VulnDetectionTool.webProbe || VulnDetectionTool.openVas => null,
    VulnDetectionTool.naabu => 'naabu',
    VulnDetectionTool.nuclei => 'nuclei',
    VulnDetectionTool.nikto => 'nikto',
    VulnDetectionTool.wapiti => 'wapiti',
    VulnDetectionTool.nmapVuln || VulnDetectionTool.nmapVulners => 'nmap',
  };

  bool get requiresSoftware => executable != null;

  /// Dry Devil ejecuta la herramienta (interna, CLI o bridge remoto).
  bool get integrated => true;

  bool get usesPortList => switch (this) {
    VulnDetectionTool.naabu ||
    VulnDetectionTool.nmapVuln ||
    VulnDetectionTool.nmapVulners => true,
    _ => false,
  };

  bool get isWebScanner => switch (this) {
    VulnDetectionTool.webProbe ||
    VulnDetectionTool.nuclei ||
    VulnDetectionTool.nikto ||
    VulnDetectionTool.wapiti => true,
    _ => false,
  };

  bool get isPortScanner => this == VulnDetectionTool.naabu;

  bool get isRemote => this == VulnDetectionTool.openVas;

  /// Entra en el plan recomendado por defecto.
  bool get recommendedByDefault => switch (this) {
    VulnDetectionTool.naabu ||
    VulnDetectionTool.webProbe ||
    VulnDetectionTool.nuclei ||
    VulnDetectionTool.nikto => true,
    VulnDetectionTool.wapiti ||
    VulnDetectionTool.nmapVuln ||
    VulnDetectionTool.nmapVulners ||
    VulnDetectionTool.openVas => false,
  };

  String get installHint => switch (this) {
    VulnDetectionTool.naabu =>
      'Descargá naabu (ProjectDiscovery) y ponelo en el PATH.',
    VulnDetectionTool.webProbe => '',
    VulnDetectionTool.nuclei =>
      'Descargá nuclei (ProjectDiscovery) y actualizá las plantillas.',
    VulnDetectionTool.nikto => 'sudo apt install nikto',
    VulnDetectionTool.wapiti =>
      'pipx install wapiti3  (o: sudo apt install wapiti)',
    VulnDetectionTool.nmapVuln ||
    VulnDetectionTool.nmapVulners => 'sudo apt install nmap',
    VulnDetectionTool.openVas =>
      'Configurá un servidor OpenVAS/GVM en Ajustes.',
  };

  /// Tope de ejecución del paso. OpenVAS conserva su propio timeout remoto.
  Duration get timeout => switch (this) {
    VulnDetectionTool.naabu => const Duration(minutes: 10),
    VulnDetectionTool.webProbe => const Duration(minutes: 5),
    VulnDetectionTool.nuclei => const Duration(minutes: 20),
    VulnDetectionTool.nikto => const Duration(minutes: 20),
    VulnDetectionTool.wapiti => const Duration(minutes: 30),
    VulnDetectionTool.nmapVuln ||
    VulnDetectionTool.nmapVulners => const Duration(minutes: 10),
    VulnDetectionTool.openVas => const Duration(minutes: 60),
  };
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
