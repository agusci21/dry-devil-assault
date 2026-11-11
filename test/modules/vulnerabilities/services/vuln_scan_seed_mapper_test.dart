import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/vulnerabilities/services/host_seed/vuln_scan_seed_mapper.dart';

NmapPort _port(
  int port, {
  String service = 'unknown',
  String? product,
  String? tunnel,
  String state = 'open',
  String protocol = 'tcp',
}) {
  return NmapPort(
    port: port,
    protocol: protocol,
    state: state,
    service: service,
    product: product,
    tunnel: tunnel,
  );
}

void main() {
  const mapper = VulnScanSeedMapper();

  test('mapea puertos, webs, TLS y hallazgos NSE del host', () {
    final host = NmapHost(
      address: '192.168.1.10',
      status: NmapHostStatus.up,
      hostnames: const ['router.local'],
      scripts: const [
        NmapScript(
          id: 'smb-vuln-ms17-010',
          output: 'State: VULNERABLE\nRisk factor: HIGH\nCVE-2017-0143',
        ),
      ],
      ports: [
        _port(22, service: 'ssh', product: 'OpenSSH'),
        _port(80, service: 'http', product: 'nginx'),
        _port(443, service: 'https', product: 'nginx', tunnel: 'ssl'),
        _port(3306, service: 'mysql'),
        _port(53, service: 'domain', protocol: 'udp'),
      ],
    );

    final seed = mapper.fromNmapHost(host);

    expect(seed, isNotNull);
    expect(seed!.address, '192.168.1.10');
    expect(seed.hostname, 'router.local');
    expect(seed.openTcpPorts, [22, 80, 443, 3306]);
    expect(seed.webPorts, [80, 443]);
    expect(seed.probeHttps, isTrue);
    expect(seed.scanPortsText, '22,80,443,3306');
    expect(seed.webPortsText, '80,443');
    expect(seed.findings, hasLength(1));
    expect(seed.findings.first.cves, contains('CVE-2017-0143'));
    expect(seed.originLabel, 'Nmap · router.local');
  });

  test('usa puertos web habituales aunque nmap no reconozca el servicio', () {
    final host = NmapHost(
      address: '10.0.0.5',
      status: NmapHostStatus.up,
      ports: [
        _port(8080, service: 'unknown'),
        _port(8443, service: 'unknown'),
      ],
    );

    final seed = mapper.fromNmapHost(host);

    expect(seed, isNotNull);
    expect(seed!.webPorts, [8080, 8443]);
    expect(seed.probeHttps, isTrue);
  });

  test('devuelve null para hosts sin IPv4', () {
    const host = NmapHost(address: '2001:db8::1', status: NmapHostStatus.up);

    expect(mapper.fromNmapHost(host), isNull);
  });
}
