import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';

/// Contexto compartido entre los pasos del plan de detección.
///
/// Cada paso recibe lo que descubrieron los anteriores: puertos abiertos,
/// páginas web y la configuración de puertos del operador.
final class VulnScanContext extends Equatable {
  const VulnScanContext({
    this.scanPortsText = '',
    this.webPortsText = '',
    this.scanPorts = const [],
    this.webPorts = const [],
    this.openPorts = const [],
    this.webUrls = const [],
    this.probeHttps = false,
    this.deepScan = false,
  });

  /// Texto crudo para Naabu/Nmap (`80,443,8000-8100`).
  final String scanPortsText;

  /// Texto crudo de puertos web (`80,8080,8082`).
  final String webPortsText;

  /// Lista expandida de [scanPortsText].
  final List<int> scanPorts;

  /// Lista expandida de [webPortsText].
  final List<int> webPorts;

  final List<int> openPorts;
  final List<String> webUrls;
  final bool probeHttps;

  /// Activa los comandos del perfil profundo (Nuclei con todas las
  /// severidades y Nmap `vuln,vulners` en un solo paso).
  final bool deepScan;

  /// URLs que deben usar Nuclei/Nikto/Wapiti.
  ///
  /// Prioriza las páginas descubiertas por `webProbe`; si todavía no hay
  /// ninguna, construye URLs con los puertos web configurados.
  List<String> webUrlsFor(VulnTarget target) {
    if (webUrls.isNotEmpty) {
      return webUrls.toSet().toList(growable: false);
    }
    final ports = candidateWebPorts;
    final host = target.toNmapText();
    final urls = <String>[];
    if (ports.isEmpty) {
      urls.add('http://$host/');
      if (probeHttps) urls.add('https://$host/');
      return urls;
    }
    for (final port in ports) {
      final httpDefault = port == 80;
      final httpsDefault = port == 443;
      urls.add(httpDefault ? 'http://$host/' : 'http://$host:$port/');
      if (probeHttps) {
        urls.add(httpsDefault ? 'https://$host/' : 'https://$host:$port/');
      }
    }
    return urls.toSet().toList(growable: false);
  }

  VulnScanContext copyWith({
    String? scanPortsText,
    String? webPortsText,
    List<int>? scanPorts,
    List<int>? webPorts,
    List<int>? openPorts,
    List<String>? webUrls,
    bool? probeHttps,
    bool? deepScan,
  }) {
    return VulnScanContext(
      scanPortsText: scanPortsText ?? this.scanPortsText,
      webPortsText: webPortsText ?? this.webPortsText,
      scanPorts: scanPorts ?? this.scanPorts,
      webPorts: webPorts ?? this.webPorts,
      openPorts: openPorts ?? this.openPorts,
      webUrls: webUrls ?? this.webUrls,
      probeHttps: probeHttps ?? this.probeHttps,
      deepScan: deepScan ?? this.deepScan,
    );
  }

  /// Puertos que el paso web debe probar: los abiertos y los configurados,
  /// acotados para que una lista enorme no bloquee la Pi.
  List<int> get candidateWebPorts {
    // Los puertos configurados van primero: si Naabu encontró muchos, el
    // sondeo no debe quedarse sin tiempo antes de probar los web habituales.
    final ports = <int>{...webPorts, ...openPorts}.toList();
    if (ports.length <= 128) return ports;
    return ports.take(128).toList(growable: false);
  }

  @override
  List<Object?> get props => [
    scanPortsText,
    webPortsText,
    scanPorts,
    webPorts,
    openPorts,
    webUrls,
    probeHttps,
    deepScan,
  ];
}

/// Expande `80,443,8000-8100` a una lista ordenada y sin duplicados.
///
/// Devuelve una lista vacía si hay un puerto fuera de rango; la UI usa el mismo
/// parser para validar antes de arrancar.
List<int> parsePortList(String raw, {int maxPorts = 65535}) {
  final text = raw.trim();
  if (text.isEmpty) return const [];
  final ports = <int>{};
  for (final chunk in text.split(RegExp(r'[\s,;]+'))) {
    if (chunk.isEmpty) continue;
    final range = chunk.split('-');
    if (range.length == 2) {
      final start = int.tryParse(range[0]);
      final end = int.tryParse(range[1]);
      if (start == null || end == null) return const [];
      if (start < 1 || end > 65535 || start > end) return const [];
      if (ports.length + (end - start + 1) > maxPorts) return const [];
      for (var port = start; port <= end; port++) {
        ports.add(port);
      }
      continue;
    }
    final port = int.tryParse(chunk);
    if (port == null || port < 1 || port > 65535) return const [];
    ports.add(port);
    if (ports.length > maxPorts) return const [];
  }
  final sorted = ports.toList()..sort();
  return List<int>.unmodifiable(sorted);
}

/// Normaliza el texto de puertos para pasarlo a Naabu/Nmap.
String normalizePortsText(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return '';
  return text
      .split(RegExp(r'[\s,;]+'))
      .where((chunk) => chunk.isNotEmpty)
      .join(',');
}
