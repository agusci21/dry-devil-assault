import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

void main() {
  group('BettercapRun', () {
    final run = BettercapRun(
      id: '20261030-120000-abcd',
      startedAt: DateTime.utc(2026, 10, 30, 12),
      endedAt: DateTime.utc(2026, 10, 30, 12, 5),
      interfaceName: 'eth0',
      targets: const [
        BettercapRunTarget(
          mac: 'aa:bb:cc:dd:ee:01',
          ipv4: '192.168.1.20',
          hostname: 'host-20',
        ),
      ],
      techniques: const {
        BettercapTechnique.httpsProxy,
        BettercapTechnique.arpSpoof,
      },
      durationSeconds: 300,
      reason: BettercapStopReason.timeout,
      result: BettercapRunResult.stopped,
      eventCounts: const {'endpoint.new': 3, 'net.sniff': 2},
      exportPath: '/var/log/dry_devil/bettercap/20261030-120000-abcd.jsonl',
    );

    test('serializa con schema_version 1 y enums por nombre', () {
      final json = run.toJson();
      expect(json['schema_version'], 1);
      expect(json['id'], run.id);
      expect(json['techniques'], ['arp.spoof', 'https.proxy']);
      expect(json['reason'], 'timeout');
      expect(json['result'], 'stopped');
      expect(json['event_counts'], {'endpoint.new': 3, 'net.sniff': 2});
      expect(json.containsKey('credentials'), isFalse);
    });

    test('roundtrip por mapa y por cadena JSON', () {
      expect(BettercapRun.fromJson(run.toJson()), run);
      expect(BettercapRun.fromJson(jsonEncode(run.toJson())), run);
      expect(run.key, 'run_${run.id}');
      expect(run.eventTotal, 5);
      expect(run.orderedTechniques, [
        BettercapTechnique.arpSpoof,
        BettercapTechnique.httpsProxy,
      ]);
    });

    test('tolera campos faltantes y valores desconocidos', () {
      final parsed = BettercapRun.fromJson({
        'schema_version': '1',
        'id': '20261030-120000-abcd',
        'started_at': '2026-10-30T12:00:00.000Z',
        'targets': [
          {'mac': 'aa:bb:cc:dd:ee:01', 'ipv4': '192.168.1.20'},
          {'mac': null},
        ],
        'techniques': ['net.sniff', 'desconocida'],
        'duration_seconds': -5,
        'reason': 'otro',
        'result': 'otro',
        'event_counts': {'net.sniff': -1, 'x': '4', '': 2},
      });

      expect(parsed, isNotNull);
      expect(parsed!.endedAt, parsed.startedAt);
      expect(parsed.interfaceName, '');
      expect(parsed.targets, hasLength(1));
      expect(parsed.techniques, {BettercapTechnique.netSniff});
      expect(parsed.durationSeconds, 0);
      expect(parsed.reason, BettercapStopReason.failed);
      expect(parsed.result, BettercapRunResult.failed);
      expect(parsed.eventCounts, {'net.sniff': 0, 'x': 4});
      expect(parsed.eventTotal, 4);
      expect(parsed.exportPath, isNull);
      expect(parsed.errorCode, isNull);
    });

    test('devuelve null para documentos corruptos o versión desconocida', () {
      expect(BettercapRun.fromJson(null), isNull);
      expect(BettercapRun.fromJson('no-json'), isNull);
      expect(BettercapRun.fromJson('[]'), isNull);
      expect(
        BettercapRun.fromJson({'started_at': '2026-10-30T12:00:00Z'}),
        isNull,
      );
      expect(BettercapRun.fromJson({'id': 'x'}), isNull);
      expect(
        BettercapRun.fromJson({
          'schema_version': 2,
          'id': 'x',
          'started_at': '2026-10-30T12:00:00Z',
        }),
        isNull,
      );
    });

    test('copyWith reemplaza solo lo indicado', () {
      final changed = run.copyWith(
        id: 'otro',
        endedAt: DateTime.utc(2026, 10, 30, 13),
        interfaceName: 'wlan0',
        durationSeconds: 10,
        reason: BettercapStopReason.manual,
        result: BettercapRunResult.failed,
        eventCounts: const {'dns.spoof': 1},
        errorCode: 'run_failed',
      );
      expect(changed.id, 'otro');
      expect(changed.interfaceName, 'wlan0');
      expect(changed.durationSeconds, 10);
      expect(changed.reason, BettercapStopReason.manual);
      expect(changed.result, BettercapRunResult.failed);
      expect(changed.errorCode, 'run_failed');
      expect(changed.exportPath, run.exportPath);
      expect(run.copyWith(), run);
      expect(changed, isNot(run));
    });
  });
}
