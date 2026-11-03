import 'package:equatable/equatable.dart';

/// Página o servicio web descubierto durante la detección.
///
/// Se usa para reportar servidores web locales (Apache, Tomcat, nginx, etc.)
/// incluso cuando no hay una vulnerabilidad confirmada. La clave estable es la
/// URL completa, sin barra final duplicada.
final class VulnWebPage extends Equatable {
  const VulnWebPage({
    required this.url,
    required this.host,
    required this.port,
    required this.scheme,
    this.statusCode,
    this.server,
    this.title,
    this.source = 'web-probe',
  });

  /// URL canónica, por ejemplo `http://192.168.1.10:8080/`.
  final String url;
  final String host;
  final int port;
  final String scheme;
  final int? statusCode;

  /// Cabecera `Server` o banner detectado.
  final String? server;

  /// Título HTML, si se pudo leer.
  final String? title;

  /// Herramienta que lo descubrió (`web-probe`, `nuclei`, `nikto`, `wapiti`).
  final String source;

  String get key => url;

  bool get isHttps => scheme == 'https';

  @override
  List<Object?> get props => [
    url,
    host,
    port,
    scheme,
    statusCode,
    server,
    title,
    source,
  ];
}
