import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';

DosRunRecord _record({String target = ''}) {
  return DosRunRecord(
    id: 'run-1',
    startedAt: DateTime.utc(2026, 1, 1, 12),
    finishedAt: DateTime.utc(2026, 1, 1, 12, 0, 30),
    techniqueId: 'dhcp_starvation',
    family: DosFamily.resource,
    target: target,
    outcome: DosOutcome.completed,
    interfaceName: 'eth0',
    options: const {'count': 100},
  );
}

Map<String, dynamic> _roundTrip(DosRunRecord record) {
  return jsonDecode(jsonEncode(record.toJson())) as Map<String, dynamic>;
}

void main() {
  group('DosRunRecord.fromJson target', () {
    test('acepta y conserva un target vacío para técnicas locales', () {
      final record = _record();

      final decoded = DosRunRecord.fromJson(_roundTrip(record));

      expect(decoded, isNotNull);
      expect(decoded!.target, isEmpty);
      expect(decoded, record);
    });

    test('un target ausente sigue invalidando el registro', () {
      final json = _record().toJson()..remove('target');

      expect(DosRunRecord.fromJson(json), isNull);
    });

    test('un target que no es String sigue invalidando el registro', () {
      final json = {..._record().toJson(), 'target': 123};

      expect(DosRunRecord.fromJson(json), isNull);
    });

    test('mantiene compatibilidad con registros viejos con target', () {
      final json = {
        'id': 'old-run',
        'startedAt': '2025-12-01T10:00:00.000Z',
        'finishedAt': '2025-12-01T10:00:15.000Z',
        'techniqueId': 'arp_flood',
        'family': 'resource',
        'target': '192.168.1.10',
        'outcome': 'completed',
        'interfaceName': 'eth0',
      };

      final decoded = DosRunRecord.fromJson(json);

      expect(decoded, isNotNull);
      expect(decoded!.target, '192.168.1.10');
      expect(decoded.interfaceName, 'eth0');
      expect(decoded.options, isEmpty);
    });
  });
}
