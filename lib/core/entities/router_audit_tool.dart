import 'package:dry_devil/core/entities/router_probe_policy.dart';

/// Herramientas de auditoría del router, ordenadas de liviana a pesada.
///
/// El orden del enum es el orden de ejecución: primero las integradas y
/// livianas, después las que requieren software externo.
enum RouterAuditTool {
  http,
  nmap,
  nuclei,
  webdriver,
  hydra,
  routersploit,
  zap,
  openvas,
}

/// Metadatos, requisitos y política de sondeo de cada [RouterAuditTool].
extension RouterAuditToolInfo on RouterAuditTool {
  /// Nombre completo de la herramienta.
  String get label => switch (this) {
    RouterAuditTool.http => 'Motor HTTP',
    RouterAuditTool.nmap => 'Nmap NSE',
    RouterAuditTool.nuclei => 'Nuclei',
    RouterAuditTool.webdriver => 'Chromium/WebDriver',
    RouterAuditTool.hydra => 'Hydra',
    RouterAuditTool.routersploit => 'RouterSploit',
    RouterAuditTool.zap => 'ZAP',
    RouterAuditTool.openvas => 'OpenVAS/GVM',
  };

  /// Nombre corto para listas y botones.
  String get shortLabel => switch (this) {
    RouterAuditTool.http => 'HTTP',
    RouterAuditTool.nmap => 'Nmap',
    RouterAuditTool.nuclei => 'Nuclei',
    RouterAuditTool.webdriver => 'WebDriver',
    RouterAuditTool.hydra => 'Hydra',
    RouterAuditTool.routersploit => 'RtrSploit',
    RouterAuditTool.zap => 'ZAP',
    RouterAuditTool.openvas => 'OpenVAS',
  };

  /// Descripción breve de lo que hace.
  String get description => switch (this) {
    RouterAuditTool.http => 'HTTP directo · defaults + diccionario',
    RouterAuditTool.nmap => 'Scripts de cuentas por defecto',
    RouterAuditTool.nuclei => 'Templates de CVEs/default-login',
    RouterAuditTool.webdriver => 'Login SPA con navegador real',
    RouterAuditTool.hydra => 'Fuerza bruta HTTP',
    RouterAuditTool.routersploit => 'Exploits de routers',
    RouterAuditTool.zap => 'Escaneo web',
    RouterAuditTool.openvas => 'Gestión de vulnerabilidades',
  };

  /// Ejecutables que deben existir en el sistema.
  List<String> get executables => switch (this) {
    RouterAuditTool.http => const [],
    RouterAuditTool.nmap => const ['nmap'],
    RouterAuditTool.nuclei => const ['nuclei'],
    RouterAuditTool.webdriver => const ['chromedriver', 'chromium'],
    RouterAuditTool.hydra => const ['hydra'],
    RouterAuditTool.routersploit => const ['routersploit', 'rsf.py'],
    RouterAuditTool.zap => const ['zap.sh', 'zap-baseline.py'],
    RouterAuditTool.openvas => const ['omp', 'gvm-cli'],
  };

  /// La herramienta necesita software externo instalado.
  bool get requiresSoftware => executables.isNotEmpty;

  /// Todos los ejecutables deben existir (no basta con uno).
  bool get requiresAllExecutables => this == RouterAuditTool.webdriver;

  /// Dry Devil ejecuta la herramienta por sí mismo.
  bool get integrated => switch (this) {
    RouterAuditTool.http ||
    RouterAuditTool.nmap ||
    RouterAuditTool.nuclei ||
    RouterAuditTool.webdriver => true,
    RouterAuditTool.hydra ||
    RouterAuditTool.routersploit ||
    RouterAuditTool.zap ||
    RouterAuditTool.openvas => false,
  };

  /// El sondeo necesita un navegador real (WebDriver).
  bool get usesBrowser => probePolicy?.usesBrowser ?? false;

  /// Usa el diccionario de credenciales seleccionado.
  bool get usesDictionary => switch (this) {
    RouterAuditTool.http ||
    RouterAuditTool.webdriver ||
    RouterAuditTool.hydra => true,
    RouterAuditTool.nmap ||
    RouterAuditTool.nuclei ||
    RouterAuditTool.routersploit ||
    RouterAuditTool.zap ||
    RouterAuditTool.openvas => false,
  };

  /// Pista de instalación mostrada cuando falta el software.
  String get installHint => switch (this) {
    RouterAuditTool.http => '',
    RouterAuditTool.nmap => 'sudo apt install nmap',
    RouterAuditTool.nuclei => 'Descargá nuclei desde ProjectDiscovery',
    RouterAuditTool.webdriver => 'sudo apt install chromium-driver',
    RouterAuditTool.hydra => 'sudo apt install hydra',
    RouterAuditTool.routersploit => 'pipx install routersploit',
    RouterAuditTool.zap => 'sudo apt install zaproxy',
    RouterAuditTool.openvas =>
      'OpenVAS es parte de GVM: instalá Greenbone Community Edition '
          '(contenedores/repo, no apt simple)',
  };

  /// Política de sondeo HTTP/WebDriver, o `null` si no aplica.
  RouterProbePolicy? get probePolicy => switch (this) {
    RouterAuditTool.http => const RouterProbePolicy(
      usesBrowser: false,
      maxAttempts: 400,
      browserAttempts: 0,
      attemptDelay: Duration(milliseconds: 100),
      deadline: Duration(seconds: 180),
    ),
    RouterAuditTool.webdriver => const RouterProbePolicy(
      usesBrowser: true,
      maxAttempts: 120,
      browserAttempts: 100,
      attemptDelay: Duration(milliseconds: 100),
      deadline: Duration(seconds: 300),
    ),
    RouterAuditTool.nmap ||
    RouterAuditTool.nuclei ||
    RouterAuditTool.hydra ||
    RouterAuditTool.routersploit ||
    RouterAuditTool.zap ||
    RouterAuditTool.openvas => null,
  };
}
