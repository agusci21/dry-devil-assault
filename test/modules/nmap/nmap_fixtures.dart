import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

NmapScanReport sampleScanReport() {
  return NmapScanReport(
    commandLine: 'nmap -sV -O 10.0.0.0/24',
    startedAt: DateTime.utc(2026, 10, 21, 21),
    finishedAt: DateTime.utc(2026, 10, 21, 21, 0, 5),
    stats: const NmapRunStats(
      elapsedSeconds: 5,
      exitCode: 0,
      hostsUp: 2,
      hostsDown: 1,
      hostsTotal: 3,
    ),
    hosts: const [
      NmapHost(
        address: '10.0.0.1',
        status: NmapHostStatus.up,
        addresses: [
          NmapAddress(address: '10.0.0.1', type: 'ipv4'),
          NmapAddress(
            address: 'AA:BB:CC:DD:EE:FF',
            type: 'mac',
            vendor: 'Acme',
          ),
        ],
        hostnames: ['router.local'],
        reason: 'syn-ack',
        ports: [
          NmapPort(
            port: 22,
            protocol: 'tcp',
            state: 'open',
            service: 'ssh',
            reason: 'syn-ack',
            product: 'OpenSSH',
            version: '9.6',
            extraInfo: 'Ubuntu',
            osType: 'Linux',
            deviceType: 'router',
            tunnel: 'ssl',
            cpes: ['cpe:/a:openbsd:openssh:9.6'],
            scripts: [NmapScript(id: 'ssh-hostkey', output: 'SHA256:abc')],
          ),
          NmapPort(port: 80, protocol: 'tcp', state: 'closed', service: ''),
        ],
        extraPorts: [
          NmapExtraPorts(
            state: 'closed',
            count: 998,
            protocol: 'tcp',
            reason: 'reset',
          ),
        ],
        scripts: [NmapScript(id: 'smb-os-discovery', output: 'Linux')],
        osMatches: [
          NmapOsMatch(
            name: 'Linux 5.X',
            accuracy: 98,
            classes: [
              NmapOsClass(
                type: 'general purpose',
                vendor: 'Linux',
                osFamily: 'Linux',
                osGen: '5.X',
                accuracy: 98,
                cpes: ['cpe:/o:linux:linux_kernel:5'],
              ),
            ],
          ),
        ],
        trace: [
          NmapHop(ttl: 1, address: '10.0.0.254', host: 'gw.local', rtt: 1.2),
          NmapHop(ttl: 2, address: '10.0.0.1'),
        ],
        uptimeSeconds: 3661,
        distance: 2,
        latencyMs: 1.5,
      ),
      NmapHost(address: '10.0.0.2', status: NmapHostStatus.up),
      NmapHost(
        address: '10.0.0.3',
        status: NmapHostStatus.down,
        addresses: [NmapAddress(address: '10.0.0.3', type: 'ipv4')],
      ),
    ],
  );
}

NmapScanRecord sampleScanRecord({NmapScanReport? report}) {
  final finishedAt = DateTime.utc(2026, 10, 21, 21, 0, 5);
  return NmapScanRecord(
    id: 'record-1',
    command: 'nmap -sV -O 10.0.0.0/24',
    targets: const ['10.0.0.0/24'],
    outcome: NmapScanOutcome.completed,
    startedAt: DateTime.utc(2026, 10, 21, 21),
    finishedAt: finishedAt,
    duration: const Duration(seconds: 5),
    savedAt: DateTime.utc(2026, 10, 21, 21, 0, 6),
    exitCode: 0,
    report: report ?? sampleScanReport(),
  );
}
