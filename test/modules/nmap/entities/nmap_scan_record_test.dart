import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

import '../nmap_fixtures.dart';

void main() {
  group('NmapScanRecord', () {
    test('round-trips a full record with its report', () {
      final record = sampleScanRecord();
      final parsed = NmapScanRecord.fromMap(record.toMap());

      expect(parsed, record);
      expect(parsed?.network, '10.0.0.0/24');
      expect(parsed?.hostCount, 2);
      expect(parsed?.openPortCount, 1);
      expect(parsed?.report?.hosts, hasLength(3));
      expect(parsed?.report?.hosts.first.ports.first.scripts, hasLength(1));
      expect(parsed?.report?.hosts.first.osMatches.first.classes, hasLength(1));
      expect(parsed?.report?.hosts.first.trace, hasLength(2));
      expect(parsed?.hashCode, record.hashCode);
    });

    test('round-trips a cancelled scan without report', () {
      final record = NmapScanRecord(
        id: 'cancelled',
        command: 'nmap 10.0.0.1',
        targets: const [],
        outcome: NmapScanOutcome.cancelled,
        startedAt: DateTime.utc(2026),
        finishedAt: DateTime.utc(2026, 1, 1, 0, 0, 1),
        duration: const Duration(seconds: 1),
        savedAt: DateTime.utc(2026, 1, 1, 0, 0, 2),
      );

      final parsed = NmapScanRecord.fromMap(record.toMap());

      expect(parsed, record);
      expect(parsed?.network, '—');
      expect(parsed?.hostCount, 0);
      expect(parsed?.openPortCount, 0);
      expect(parsed?.report, isNull);
      expect(parsed?.exitCode, isNull);
    });

    test('withReport replaces only the report', () {
      final record = sampleScanRecord(report: null);
      final withReport = record.withReport(sampleScanReport());

      expect(withReport.id, record.id);
      expect(withReport.command, record.command);
      expect(withReport.report, sampleScanReport());
      expect(withReport.hostCount, 2);
    });

    test('rejects invalid top-level documents', () {
      expect(NmapScanRecord.fromMap(null), isNull);
      expect(NmapScanRecord.fromMap('not-a-map'), isNull);
      expect(NmapScanRecord.fromMap({}), isNull);
      expect(
        NmapScanRecord.fromMap({
          'id': 'x',
          'command': '   ',
          'startedAt': '2026-01-01T00:00:00Z',
          'finishedAt': '2026-01-01T00:00:01Z',
          'savedAt': '2026-01-01T00:00:02Z',
        }),
        isNull,
      );
      expect(
        NmapScanRecord.fromMap({
          'id': 'x',
          'command': 'nmap',
          'startedAt': 'bad',
          'finishedAt': 'bad',
          'savedAt': 'bad',
        }),
        isNull,
      );
    });

    test('tolerates corrupt nested values', () {
      final map = sampleScanRecord().toMap();
      map['durationMs'] = '2500';
      map['outcome'] = 'unknown-outcome';
      map['targets'] = ['10.0.0.1', '', 3];
      map['exitCode'] = 1.9;
      final report = map['report']! as Map<String, dynamic>;
      report['startedAt'] = 'bad';
      report['commandLine'] = '   ';
      report['stats'] = {
        'elapsedSeconds': '5',
        'exitCode': 0.0,
        'hostsUp': null,
        'hostsDown': '1',
      };
      final hosts = [...(report['hosts']! as List), 'not-a-host'];
      report['hosts'] = hosts;
      final host = hosts.first as Map<String, dynamic>;
      host['status'] = 'strange';
      host['reason'] = '   ';
      host['latencyMs'] = 2;
      host['addresses'] = [
        null,
        {'type': 'ipv4'},
        {'address': '10.0.0.1', 'type': ''},
        {'address': '10.0.0.2', 'type': 'ipv6'},
      ];
      host['hostnames'] = ['router.local', '', 7];
      host['ports'] = [
        null,
        {'port': 'bad'},
        {
          'port': 22.0,
          'protocol': '',
          'state': '',
          'service': '',
          'cpes': ['cpe:/a:x', '', 3],
          'scripts': [
            null,
            {'id': '', 'output': ''},
          ],
        },
      ];
      host['extraPorts'] = [
        null,
        {'state': '', 'count': '2'},
      ];
      host['scripts'] = [null];
      host['osMatches'] = [
        null,
        {'name': ''},
        {
          'name': 'Linux',
          'accuracy': '90',
          'classes': [
            null,
            {
              'type': '',
              'cpes': ['cpe:/o:linux', '', 2],
            },
          ],
        },
      ];
      host['trace'] = [
        null,
        {'ttl': 'bad', 'address': '', 'rtt': '1.5'},
      ];

      final parsed = NmapScanRecord.fromMap(map);

      expect(parsed, isNotNull);
      expect(parsed?.outcome, NmapScanOutcome.failed);
      expect(parsed?.duration, const Duration(milliseconds: 2500));
      expect(parsed?.exitCode, 1);
      expect(parsed?.targets, ['10.0.0.1', '3']);
      expect(parsed?.report?.startedAt, isNull);
      expect(parsed?.report?.commandLine, isNull);
      expect(parsed?.report?.stats.hostsUp, 0);
      expect(parsed?.report?.stats.hostsDown, 1);
      expect(parsed?.report?.stats.hostsTotal, 0);
      expect(parsed?.report?.hosts, hasLength(3));
      final parsedHost = parsed!.report!.hosts.first;
      expect(parsedHost.status, NmapHostStatus.unknown);
      expect(parsedHost.reason, isNull);
      expect(parsedHost.latencyMs, 2.0);
      expect(parsedHost.addresses, hasLength(2));
      expect(parsedHost.addresses.first.type, 'unknown');
      expect(parsedHost.hostnames, ['router.local', '7']);
      expect(parsedHost.ports, hasLength(1));
      expect(parsedHost.ports.single.port, 22);
      expect(parsedHost.ports.single.protocol, 'tcp');
      expect(parsedHost.ports.single.state, 'unknown');
      expect(parsedHost.ports.single.service, '');
      expect(parsedHost.ports.single.cpes, ['cpe:/a:x', '3']);
      expect(parsedHost.ports.single.scripts, hasLength(2));
      expect(parsedHost.ports.single.scripts.first.id, 'script');
      expect(parsedHost.extraPorts, hasLength(2));
      expect(parsedHost.extraPorts.first.count, 0);
      expect(parsedHost.extraPorts.last.count, 2);
      expect(parsedHost.scripts.single.id, 'script');
      expect(parsedHost.osMatches, hasLength(1));
      expect(parsedHost.osMatches.single.accuracy, 90);
      expect(parsedHost.osMatches.single.classes.last.cpes, [
        'cpe:/o:linux',
        '2',
      ]);
      expect(parsedHost.trace, hasLength(2));
      expect(parsedHost.trace.first.address, '?');
      expect(parsedHost.trace.last.rtt, 1.5);
    });

    test('accepts a report with a non-list hosts field', () {
      final map = sampleScanRecord().toMap();
      final report = map['report']! as Map<String, dynamic>;
      report['hosts'] = 'bad';

      final parsed = NmapScanRecord.fromMap(map);

      expect(parsed, isNotNull);
      expect(parsed?.report?.hosts, isEmpty);
    });

    test('accepts a report without stats or dates', () {
      final map = sampleScanRecord().toMap();
      final report = map['report']! as Map<String, dynamic>;
      report['stats'] = null;
      report['startedAt'] = null;
      report['finishedAt'] = null;

      final parsed = NmapScanRecord.fromMap(map);

      expect(parsed?.report?.stats, const NmapRunStats());
      expect(parsed?.report?.startedAt, isNull);
      expect(parsed?.report?.finishedAt, isNull);
    });

    test('ignores a report that is not a map', () {
      final map = sampleScanRecord().toMap();
      map['report'] = 'bad';

      final parsed = NmapScanRecord.fromMap(map);

      expect(parsed, isNotNull);
      expect(parsed?.report, isNull);
    });
  });
}
