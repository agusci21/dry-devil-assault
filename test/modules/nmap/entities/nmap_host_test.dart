import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host_suggestion.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

void main() {
  const address = NmapAddress(
    address: '10.0.0.1',
    type: 'ipv4',
    vendor: 'Acme',
  );
  const script = NmapScript(id: 'http-title', output: 'Welcome');
  const openPort = NmapPort(
    port: 80,
    protocol: 'tcp',
    state: 'open',
    service: 'http',
    reason: 'syn-ack',
    product: 'nginx',
    version: '1.24',
    extraInfo: 'Ubuntu',
    osType: 'Linux',
    deviceType: 'router',
    tunnel: 'ssl',
    cpes: ['cpe:/a:nginx:nginx:1.24'],
    scripts: [script],
  );
  const closedPort = NmapPort(
    port: 22,
    protocol: 'tcp',
    state: 'closed',
    service: '',
  );

  test('NmapAddress and NmapScript are value objects', () {
    expect(
      address,
      const NmapAddress(address: '10.0.0.1', type: 'ipv4', vendor: 'Acme'),
    );
    expect(
      address.hashCode,
      const NmapAddress(
        address: '10.0.0.1',
        type: 'ipv4',
        vendor: 'Acme',
      ).hashCode,
    );
    expect(script, const NmapScript(id: 'http-title', output: 'Welcome'));
    expect(
      script.hashCode,
      const NmapScript(id: 'http-title', output: 'Welcome').hashCode,
    );
  });

  test('NmapPort describes state, label and service variants', () {
    expect(openPort.isOpen, isTrue);
    expect(closedPort.isOpen, isFalse);
    expect(openPort.label, '80/tcp');
    expect(openPort.serviceLabel, 'ssl/http nginx 1.24 (Ubuntu)');
    expect(closedPort.serviceLabel, 'servicio desconocido');
    expect(
      const NmapPort(
        port: 1,
        protocol: 'udp',
        state: 'open',
        service: 'dns',
      ).serviceLabel,
      'dns',
    );
    expect(
      const NmapPort(
        port: 1,
        protocol: 'tcp',
        state: 'open',
        service: 'http',
        product: '',
        version: '',
      ).serviceLabel,
      'http',
    );
    expect(openPort, isNot(closedPort));
    expect(openPort.hashCode, openPort.hashCode);
  });

  test('NmapExtraPorts is a value object', () {
    const extra = NmapExtraPorts(
      state: 'closed',
      count: 990,
      protocol: 'tcp',
      reason: 'reset',
    );
    expect(
      extra,
      const NmapExtraPorts(
        state: 'closed',
        count: 990,
        protocol: 'tcp',
        reason: 'reset',
      ),
    );
    expect(extra.hashCode, extra.hashCode);
  });

  test('NmapOsClass and NmapOsMatch expose compact labels', () {
    const osClass = NmapOsClass(
      type: 'general purpose',
      vendor: 'Linux',
      osFamily: 'Linux',
      osGen: '5.X',
      accuracy: 98,
      cpes: ['cpe:/o:linux:linux_kernel:5'],
    );
    const match = NmapOsMatch(
      name: 'Linux 5.X',
      accuracy: 98,
      classes: [osClass],
    );
    expect(osClass.label, 'general purpose · Linux · 5.X');
    expect(const NmapOsClass().label, 'Sin clasificar');
    expect(
      match,
      const NmapOsMatch(name: 'Linux 5.X', accuracy: 98, classes: [osClass]),
    );
    expect(match.hashCode, match.hashCode);
  });

  test('NmapHop is a value object', () {
    const hop = NmapHop(
      ttl: 1,
      address: '10.0.0.254',
      host: 'gw.local',
      rtt: 1.2,
    );
    expect(
      hop,
      const NmapHop(ttl: 1, address: '10.0.0.254', host: 'gw.local', rtt: 1.2),
    );
    expect(hop.hashCode, hop.hashCode);
  });

  test('NmapHost derives display name, ports and OS helpers', () {
    const host = NmapHost(
      address: '10.0.0.1',
      status: NmapHostStatus.up,
      addresses: [address],
      hostnames: ['router.local'],
      reason: 'syn-ack',
      ports: [openPort, closedPort],
      extraPorts: [NmapExtraPorts(state: 'closed', count: 1)],
      scripts: [script],
      osMatches: [NmapOsMatch(name: 'Linux 5.X', accuracy: 98)],
      trace: [NmapHop(ttl: 1, address: '10.0.0.254')],
      uptimeSeconds: 123,
      distance: 2,
      latencyMs: 1.5,
    );

    expect(host.isUp, isTrue);
    expect(host.displayName, 'router.local');
    expect(host.openPorts, [openPort]);
    expect(host.macAddress, isNull);
    expect(host.bestOs?.name, 'Linux 5.X');
    expect(host.osLabel, 'Linux 5.X');
    expect(host.hashCode, host.hashCode);

    const noNames = NmapHost(address: '10.0.0.2', status: NmapHostStatus.down);
    expect(noNames.displayName, '10.0.0.2');
    expect(noNames.isUp, isFalse);
    expect(noNames.bestOs, isNull);
    expect(noNames.osLabel, isNull);
    expect(noNames.openPorts, isEmpty);
  });

  test('NmapHost finds a MAC address among the reported addresses', () {
    const host = NmapHost(
      address: '10.0.0.1',
      status: NmapHostStatus.up,
      addresses: [
        NmapAddress(address: '10.0.0.1', type: 'ipv4'),
        NmapAddress(address: 'AA:BB', type: 'mac', vendor: 'Acme'),
      ],
    );
    expect(host.macAddress?.address, 'AA:BB');
    expect(host.macAddress?.vendor, 'Acme');
  });

  test('NmapOsFamily classifies common nmap strings', () {
    final cases = <String, NmapOsFamily>{
      'Android 13': NmapOsFamily.android,
      'iPhone OS': NmapOsFamily.ios,
      'iPad': NmapOsFamily.ios,
      'Windows 10': NmapOsFamily.windows,
      'macOS Ventura': NmapOsFamily.macos,
      'Darwin 22': NmapOsFamily.macos,
      'OS X': NmapOsFamily.macos,
      'Apple': NmapOsFamily.macos,
      'Linux 5.X': NmapOsFamily.linux,
      'Ubuntu': NmapOsFamily.linux,
      'Debian': NmapOsFamily.linux,
      'Raspbian': NmapOsFamily.linux,
      'CentOS': NmapOsFamily.linux,
      'Fedora': NmapOsFamily.linux,
      'Red Hat': NmapOsFamily.linux,
      'OpenWrt': NmapOsFamily.linux,
      'Printer': NmapOsFamily.printer,
      'Print server': NmapOsFamily.printer,
      'Router': NmapOsFamily.networkDevice,
      'Switch': NmapOsFamily.networkDevice,
      'Firewall': NmapOsFamily.networkDevice,
      'Access point': NmapOsFamily.networkDevice,
      'Network device': NmapOsFamily.networkDevice,
      'Embedded': NmapOsFamily.embedded,
      'Specialized': NmapOsFamily.embedded,
      'VoIP': NmapOsFamily.embedded,
      'Phone': NmapOsFamily.embedded,
      'Camera': NmapOsFamily.embedded,
      'Media device': NmapOsFamily.embedded,
      'Unix': NmapOsFamily.unix,
      'FreeBSD': NmapOsFamily.unix,
      'Solaris': NmapOsFamily.unix,
      'AIX': NmapOsFamily.unix,
      'Unknown': NmapOsFamily.unknown,
    };
    for (final entry in cases.entries) {
      expect(NmapOsFamily.detect([entry.key]), entry.value, reason: entry.key);
    }
    expect(NmapOsFamily.detect(const []), NmapOsFamily.unknown);
    expect(NmapOsFamily.detect([null, 'Linux']), NmapOsFamily.linux);
  });

  test('NmapOsMatch and NmapHost derive version and family', () {
    const noVersion = NmapOsClass(type: 'general purpose');
    const withVersion = NmapOsClass(
      osFamily: 'Linux',
      osGen: '5.X',
      vendor: 'Linux',
    );
    const lowMatch = NmapOsMatch(name: 'Linux 4.X', accuracy: 40);
    const highMatch = NmapOsMatch(
      name: 'Linux 5.X',
      accuracy: 95,
      classes: [noVersion, withVersion],
    );
    expect(highMatch.versionLabel, '5.X');
    expect(lowMatch.versionLabel, isNull);

    const host = NmapHost(
      address: '10.0.0.1',
      status: NmapHostStatus.up,
      osMatches: [lowMatch, highMatch],
    );
    expect(host.bestOs, highMatch);
    expect(host.osFamily, NmapOsFamily.linux);
    expect(host.osVersionLabel, '5.X');

    const fallback = NmapHost(
      address: '10.0.0.2',
      status: NmapHostStatus.up,
      ports: [
        NmapPort(
          port: 80,
          protocol: 'tcp',
          state: 'open',
          service: 'http',
          osType: 'Linux',
          deviceType: 'router',
        ),
      ],
    );
    expect(fallback.osFamily, NmapOsFamily.linux);
    expect(fallback.osVersionLabel, 'Linux');

    const unknown = NmapHost(
      address: '10.0.0.3',
      status: NmapHostStatus.unknown,
    );
    expect(unknown.osFamily, NmapOsFamily.unknown);
    expect(unknown.osVersionLabel, isNull);
  });

  test('NmapHost extracts vulnerabilities and CVEs from NSE output', () {
    const critical = NmapScript(
      id: 'ssl-heartbleed',
      output:
          'State: VULNERABLE\n'
          'Risk factor: Critical\n'
          'Title: Heartbleed\n'
          'IDs: CVE:CVE-2014-0160',
    );
    const high = NmapScript(
      id: 'smb-vuln-ms17-010',
      output:
          'State: VULNERABLE\n'
          'Risk factor: HIGH\n'
          'IDs: CVE:CVE-2017-0143',
    );
    const medium = NmapScript(
      id: 'http-vuln-medium',
      output: 'State: LIKELY VULNERABLE\nRisk factor: Medium',
    );
    const low = NmapScript(
      id: 'http-vuln-low',
      output: 'State: VULNERABLE\nRisk factor: Low',
    );
    const vulners = NmapScript(
      id: 'vulners',
      output: 'CVE-2021-1234\nCVE-2020-5678\nCVE-2021-1234',
    );
    const notVulnerable = NmapScript(
      id: 'http-vuln-old',
      output: 'State: NOT VULNERABLE\nIDs: CVE:CVE-1999-0001',
    );
    const found = NmapScript(
      id: 'rtsp-exploit',
      output: 'Found: service is exploitable',
    );
    const empty = NmapScript(id: 'vuln-empty', output: '   ');

    const port = NmapPort(
      port: 443,
      protocol: 'tcp',
      state: 'open',
      service: 'https',
      scripts: [critical, notVulnerable],
    );
    const host = NmapHost(
      address: '10.0.0.1',
      status: NmapHostStatus.up,
      scripts: [high, medium, low, vulners, found, empty],
      ports: [port],
    );

    final vulnerabilities = host.vulnerabilities;
    expect(vulnerabilities.map((item) => item.scriptId), [
      'ssl-heartbleed',
      'smb-vuln-ms17-010',
      'http-vuln-medium',
      'http-vuln-low',
      'rtsp-exploit',
      'vulners',
    ]);
    expect(vulnerabilities.first.severity, NmapVulnerabilitySeverity.critical);
    expect(vulnerabilities[0].sourceLabel, '443/tcp');
    expect(vulnerabilities[0].cves, ['CVE-2014-0160']);
    expect(vulnerabilities[1].sourceLabel, 'Host');
    expect(vulnerabilities[1].cves, ['CVE-2017-0143']);
    expect(vulnerabilities[1].severity, NmapVulnerabilitySeverity.high);
    expect(vulnerabilities[2].severity, NmapVulnerabilitySeverity.medium);
    expect(vulnerabilities[3].severity, NmapVulnerabilitySeverity.low);
    expect(vulnerabilities[4].severity, NmapVulnerabilitySeverity.unknown);
    expect(vulnerabilities[5].title, 'CVEs detectados');
    expect(vulnerabilities[5].cves, ['CVE-2020-5678', 'CVE-2021-1234']);
    expect(host.cves, [
      'CVE-2014-0160',
      'CVE-2017-0143',
      'CVE-2020-5678',
      'CVE-2021-1234',
    ]);
    expect(host.hashCode, host.hashCode);
  });

  test('NmapVulnerability exposes its source and value equality', () {
    const vulnerability = NmapVulnerability(
      scriptId: 'vuln',
      title: 'Title',
      severity: NmapVulnerabilitySeverity.high,
      cves: ['CVE-2024-0001'],
      details: 'details',
      port: 22,
      protocol: 'tcp',
    );
    expect(vulnerability.sourceLabel, '22/tcp');
    expect(
      vulnerability,
      const NmapVulnerability(
        scriptId: 'vuln',
        title: 'Title',
        severity: NmapVulnerabilitySeverity.high,
        cves: ['CVE-2024-0001'],
        details: 'details',
        port: 22,
        protocol: 'tcp',
      ),
    );
    expect(vulnerability.hashCode, vulnerability.hashCode);
    expect(
      const NmapVulnerability(
        scriptId: 'vuln',
        title: 'Title',
        severity: NmapVulnerabilitySeverity.high,
      ).sourceLabel,
      'Host',
    );
    expect(NmapVulnerabilitySeverity.values.map((item) => item.label), [
      'Crítica',
      'Alta',
      'Media',
      'Baja',
      'Sin clasificar',
    ]);
  });
  test('NmapHostSuggestion builds a focused config and command', () {
    for (final suggestion in NmapHostSuggestion.values) {
      final config = suggestion.configFor('10.0.0.42');
      expect(config.targets, '10.0.0.42');
      expect(suggestion.description, isNotEmpty);
      expect(
        suggestion.commandFor('10.0.0.42'),
        'nmap ${suggestion.flags.join(' ')} 10.0.0.42',
      );
    }

    final services = NmapHostSuggestion.services.configFor('10.0.0.42');
    expect(services.detectionFlags, contains(NmapDetectionFlag.serviceVersion));
    expect(services.timing, NmapTiming.aggressive);

    final deep = NmapHostSuggestion.deep.configFor('10.0.0.42');
    expect(deep.portPreset, NmapPortPreset.all);
    expect(deep.detectionFlags, contains(NmapDetectionFlag.versionAll));

    final vulnerabilities = NmapHostSuggestion.vulnerabilities.configFor(
      '10.0.0.42',
    );
    expect(vulnerabilities.scriptCategories, {NmapScriptCategory.vuln});

    final discovery = NmapHostSuggestion.discovery.configFor('10.0.0.42');
    expect(discovery.scriptCategories, {
      NmapScriptCategory.discovery,
      NmapScriptCategory.safe,
    });

    final udp = NmapHostSuggestion.udp.configFor('10.0.0.42');
    expect(udp.technique, NmapTechnique.tcpSynUdp);
    expect(udp.portPreset, NmapPortPreset.topPorts);
    expect(udp.topPorts, '100');
  });

  test('NmapRunStats is a value object', () {
    const stats = NmapRunStats(
      elapsedSeconds: 5,
      exitCode: 0,
      hostsUp: 2,
      hostsDown: 1,
      hostsTotal: 3,
    );
    expect(
      stats,
      const NmapRunStats(
        elapsedSeconds: 5,
        exitCode: 0,
        hostsUp: 2,
        hostsDown: 1,
        hostsTotal: 3,
      ),
    );
    expect(stats.hashCode, stats.hashCode);
  });

  test('NmapScanReport selects visible hosts and counts open ports', () {
    const up = NmapHost(
      address: '10.0.0.1',
      status: NmapHostStatus.up,
      ports: [openPort],
    );
    const down = NmapHost(address: '10.0.0.2', status: NmapHostStatus.down);
    final report = NmapScanReport(
      hosts: const [down, up],
      commandLine: 'nmap -O 10.0.0.0/24',
      startedAt: DateTime.utc(2023, 11, 14),
      finishedAt: DateTime.utc(2023, 11, 15),
    );

    expect(report.upHosts, [up]);
    expect(report.visibleHosts, [up]);
    expect(report.openPortCount, 1);
    expect(report.hashCode, report.hashCode);
    expect(report.commandLine, contains('nmap'));

    final onlyDown = NmapScanReport(hosts: const [down]);
    expect(onlyDown.upHosts, isEmpty);
    expect(onlyDown.visibleHosts, [down]);
    expect(onlyDown.openPortCount, 0);
  });
}
