import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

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
