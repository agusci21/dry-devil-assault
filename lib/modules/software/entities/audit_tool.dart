// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

/// Herramientas de auditoría que Dry Devil puede descargar desde el Home.
///
/// A diferencia de [SoftwareToolId], no dependen de un paquete apt: se instalan
/// desde releases oficiales, pipx o el repositorio de ExploitDB.
enum AuditToolId { nuclei, naabu, nikto, wapiti, searchsploit }

extension AuditToolInfo on AuditToolId {
  String get label => switch (this) {
    AuditToolId.nuclei => 'Nuclei',
    AuditToolId.naabu => 'Naabu',
    AuditToolId.nikto => 'Nikto',
    AuditToolId.wapiti => 'Wapiti',
    AuditToolId.searchsploit => 'SearchSploit',
  };

  String get executable => switch (this) {
    AuditToolId.nuclei => 'nuclei',
    AuditToolId.naabu => 'naabu',
    AuditToolId.nikto => 'nikto',
    AuditToolId.wapiti => 'wapiti',
    AuditToolId.searchsploit => 'searchsploit',
  };

  /// Argumentos para leer la versión. SearchSploit no tiene un flag de
  /// versión estable: se detecta por la existencia del ejecutable.
  List<String> get versionArguments => switch (this) {
    AuditToolId.nuclei || AuditToolId.naabu => const ['-version'],
    AuditToolId.nikto => const ['-Version'],
    AuditToolId.wapiti => const ['--version'],
    AuditToolId.searchsploit => const [],
  };

  String get description => switch (this) {
    AuditToolId.nuclei => 'CVEs, exposiciones y configuraciones débiles.',
    AuditToolId.naabu => 'Descubrimiento rápido de puertos.',
    AuditToolId.nikto => 'Servidores web, archivos y cabeceras peligrosas.',
    AuditToolId.wapiti => 'DAST web: SQLi, XSS y similares.',
    AuditToolId.searchsploit => 'Búsqueda local de exploits de ExploitDB.',
  };

  String get installHint => switch (this) {
    AuditToolId.nuclei => 'Descarga el binario oficial y actualiza templates.',
    AuditToolId.naabu => 'Descarga el binario oficial y configura raw sockets.',
    AuditToolId.nikto => 'Descarga el release oficial de Nikto.',
    AuditToolId.wapiti => 'Instala wapiti3 con pipx global.',
    AuditToolId.searchsploit => 'Clona ExploitDB y enlaza searchsploit.',
  };

  /// Nombre del repositorio upstream que se consulta para la descarga.
  String get sourceRepository => switch (this) {
    AuditToolId.nuclei || AuditToolId.naabu => 'ProjectDiscovery',
    AuditToolId.nikto => 'sullo/nikto',
    AuditToolId.wapiti => 'pipx: wapiti3',
    AuditToolId.searchsploit => 'ExploitDB',
  };
}

/// Estado de una herramienta descargable en el equipo.
final class AuditToolStatus extends Equatable {
  const AuditToolStatus({
    required this.id,
    required this.installed,
    this.version,
    this.executablePath,
    this.detail,
  });

  const AuditToolStatus.missing(this.id, {this.detail})
    : installed = false,
      version = null,
      executablePath = null;

  final AuditToolId id;
  final bool installed;

  /// Primera línea de la versión, o `null` si no se pudo leer.
  final String? version;
  final String? executablePath;

  /// Pista o motivo cuando la herramienta no está disponible.
  final String? detail;

  bool get isMissing => !installed;

  @override
  List<Object?> get props => [id, installed, version, executablePath, detail];
}
