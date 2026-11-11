// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_seed.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_finding_mapper.dart';

/// Convierte un host descubierto por Nmap en el contexto que consume el módulo
/// de Vulnerabilidades.
///
/// Es puro: no ejecuta procesos ni accede a archivos. Devuelve `null` cuando
/// el host no tiene una IPv4 que [VulnTarget] pueda representar (por ejemplo,
/// un host solo IPv6).
final class VulnScanSeedMapper {
  const VulnScanSeedMapper({
    VulnFindingMapper findingMapper = const VulnFindingMapper(),
  }) : _findingMapper = findingMapper;

  final VulnFindingMapper _findingMapper;

  /// Puertos que casi siempre hablan HTTP/HTTPS incluso si Nmap no identificó
  /// el servicio (por ejemplo, por un firewall de aplicación).
  static const Set<int> _commonWebPorts = {
    80,
    81,
    443,
    3000,
    3001,
    4443,
    5000,
    7001,
    8000,
    8008,
    8009,
    8080,
    8081,
    8082,
    8083,
    8088,
    8180,
    8181,
    8443,
    8888,
    9000,
    9090,
    9443,
  };

  static const Set<int> _httpsWebPorts = {443, 4443, 8443, 9443};

  static const List<String> _webProductHints = [
    'apache',
    'nginx',
    'tomcat',
    'iis',
    'jetty',
    'lighttpd',
    'caddy',
    'gunicorn',
    'werkzeug',
    'express',
    'haproxy',
    'traefik',
    'kestrel',
    'httpapi',
  ];

  VulnScanSeed? fromNmapHost(NmapHost host) {
    final target = VulnTarget.tryParse(host.address);
    if (target == null) return null;

    final openPorts = <int>{};
    final webPorts = <int>{};
    var probeHttps = false;

    for (final port in host.openPorts) {
      final protocol = port.protocol.trim().toLowerCase();
      if (protocol.isNotEmpty && protocol != 'tcp') continue;

      openPorts.add(port.port);
      if (_isWebPort(port)) {
        webPorts.add(port.port);
        if (_isHttpsPort(port)) probeHttps = true;
      }
    }

    // Un puerto web habitual abierto se prueba aunque Nmap no haya reconocido
    // el servicio: es barato y evita perder paneles con banners extraños.
    for (final port in openPorts) {
      if (_commonWebPorts.contains(port)) {
        webPorts.add(port);
        if (_httpsWebPorts.contains(port)) probeHttps = true;
      }
    }

    final openTcpPorts = openPorts.toList()..sort();
    final webPortList = webPorts.toList()..sort();
    final hostname = host.hostnames.isEmpty ? null : host.hostnames.first;

    return VulnScanSeed(
      address: target.toNmapText(),
      hostname: hostname,
      openTcpPorts: List<int>.unmodifiable(openTcpPorts),
      webPorts: List<int>.unmodifiable(webPortList),
      probeHttps: probeHttps,
      findings: _findingMapper.map([host]),
    );
  }

  bool _isWebPort(NmapPort port) {
    if (_commonWebPorts.contains(port.port)) return true;
    final tokens = [
      port.service,
      port.product ?? '',
      port.extraInfo ?? '',
    ].join(' ').toLowerCase();
    if (tokens.contains('http') || tokens.contains('www')) return true;
    return _webProductHints.any(tokens.contains);
  }

  bool _isHttpsPort(NmapPort port) {
    if (port.tunnel?.trim().toLowerCase() == 'ssl') return true;
    if (_httpsWebPorts.contains(port.port)) return true;
    final tokens = [
      port.service,
      port.product ?? '',
      port.extraInfo ?? '',
    ].join(' ').toLowerCase();
    return tokens.contains('https') || tokens.contains('tls');
  }
}
