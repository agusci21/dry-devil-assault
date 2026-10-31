import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

void main() {
  group('BettercapHost', () {
    test('parsea un endpoint completo y normaliza la MAC', () {
      final host = BettercapHost.fromJson({
        'mac': ' B8:27:EB:12:34:56 ',
        'ipv4': ' 192.168.1.23 ',
        'ipv6': '',
        'hostname': ' impresora ',
        'alias': null,
        'vendor': 'Raspberry Pi Foundation',
        'first_seen': '2026-10-30T12:01:00Z',
        'lastSeen': '2026-10-30T12:01:02Z',
      })!;

      expect(host.mac, 'b8:27:eb:12:34:56');
      expect(host.ipv4, '192.168.1.23');
      expect(host.ipv6, isNull);
      expect(host.hostname, 'impresora');
      expect(host.alias, isNull);
      expect(host.vendor, 'Raspberry Pi Foundation');
      expect(host.firstSeen, DateTime.utc(2026, 10, 30, 12, 1));
      expect(host.lastSeen, DateTime.utc(2026, 10, 30, 12, 1, 2));
      expect(host.meta, isEmpty);
    });

    test('acepta una cadena JSON y hace round-trip con toJson', () {
      final host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:ff',
        ipv4: '10.0.0.5',
        ipv6: 'fe80::1',
        hostname: 'nas',
        alias: 'almacenamiento',
        vendor: 'Synology',
        firstSeen: DateTime.utc(2026, 1, 1, 0, 0, 1),
        lastSeen: DateTime.utc(2026, 1, 1, 0, 0, 2),
        meta: const {'modelo': 'DS220'},
      );

      final parsed = BettercapHost.fromJson(jsonEncode(host.toJson()));

      expect(parsed, host);
      expect(parsed?.hashCode, host.hashCode);
      expect(parsed?.displayName, 'nas');
    });

    test('tolera campos ausentes, nulos o no string', () {
      final host = BettercapHost.fromJson({
        'mac': 12345,
        'ipv4': '   ',
        'ipv6': null,
        'first_seen': 'no-es-fecha',
      })!;

      expect(host.mac, '12345');
      expect(host.ipv4, isNull);
      expect(host.ipv6, isNull);
      expect(host.hostname, isNull);
      expect(host.alias, isNull);
      expect(host.vendor, isNull);
      expect(host.firstSeen, isNull);
      expect(host.lastSeen, isNull);
      expect(host.meta, isEmpty);
    });

    test('acepta DateTime directo en first_seen/last_seen', () {
      final seen = DateTime.utc(2026, 5, 1);
      final host = BettercapHost.fromJson({
        'mac': 'aa:aa:aa:aa:aa:aa',
        'first_seen': seen,
        'lastSeen': seen,
      })!;

      expect(host.firstSeen, seen);
      expect(host.lastSeen, seen);
    });

    test('rechaza valores que no son objetos o no traen MAC', () {
      expect(BettercapHost.fromJson(null), isNull);
      expect(BettercapHost.fromJson('no-json'), isNull);
      expect(BettercapHost.fromJson('[1,2]'), isNull);
      expect(BettercapHost.fromJson(42), isNull);
      expect(BettercapHost.fromJson({}), isNull);
      expect(BettercapHost.fromJson({'mac': '  '}), isNull);
    });

    test('acota meta a maxMeta y descarta claves vacías', () {
      final rawMeta = <String, Object?>{
        for (var index = 0; index < 10; index++) 'k$index': '$index',
      };
      rawMeta[''] = 'ignorada';

      final host = BettercapHost.fromJson({'mac': 'x', 'meta': rawMeta})!;

      expect(host.meta, hasLength(BettercapConstants.maxMeta));
      expect(host.meta.keys, ['k0', 'k1', 'k2', 'k3', 'k4', 'k5', 'k6', 'k7']);
      expect(host.meta.containsKey(''), isFalse);
      expect(() => host.meta['nuevo'] = 'x', throwsUnsupportedError);
    });

    test('meta convierte valores nulos a cadena vacía y tolera no-mapas', () {
      final withNull = BettercapHost.fromJson({
        'mac': 'x',
        'meta': {'modelo': null, 'version': 2},
      })!;
      final withBlankKey = BettercapHost.fromJson({
        'mac': 'x',
        'meta': {'': 'ignorada', 'ok': 'x'},
      })!;
      final noMap = BettercapHost.fromJson({'mac': 'x', 'meta': 'nope'})!;

      expect(withNull.meta, {'modelo': '', 'version': '2'});
      expect(withBlankKey.meta, {'ok': 'x'});
      expect(noMap.meta, isEmpty);
    });

    test('serializa solo los campos presentes', () {
      final full = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:ff',
        ipv4: '10.0.0.5',
        ipv6: 'fe80::1',
        hostname: 'nas',
        alias: 'almacenamiento',
        vendor: 'Synology',
        firstSeen: DateTime.utc(2026, 1, 1, 0, 0, 1),
        lastSeen: DateTime.utc(2026, 1, 1, 0, 0, 2),
        meta: const {'modelo': 'DS220'},
      ).toJson();
      final minimal = const BettercapHost(mac: 'aa:bb:cc:dd:ee:ff').toJson();

      expect(full['first_seen'], '2026-01-01T00:00:01.000Z');
      expect(full['last_seen'], '2026-01-01T00:00:02.000Z');
      expect(full['meta'], {'modelo': 'DS220'});
      expect(minimal.keys, ['mac', 'meta']);
    });

    test('elige el nombre visible por prioridad', () {
      expect(
        const BettercapHost(
          mac: 'm',
          hostname: 'impresora',
          alias: 'alias',
          ipv4: '10.0.0.5',
        ).displayName,
        'impresora',
      );
      expect(
        const BettercapHost(
          mac: 'm',
          hostname: '  ',
          alias: 'alias',
          ipv4: '10.0.0.5',
        ).displayName,
        'alias',
      );
      expect(
        const BettercapHost(
          mac: 'm',
          hostname: ' ',
          alias: ' ',
          ipv4: '10.0.0.5',
        ).displayName,
        '10.0.0.5',
      );
      expect(const BettercapHost(mac: 'm').displayName, 'm');
    });

    test('ordena IPv4 numéricamente y deja las ausentes al final', () {
      final hosts = [
        const BettercapHost(mac: '10', ipv4: '192.168.1.10'),
        const BettercapHost(mac: '09', ipv4: '192.168.1.9'),
        const BettercapHost(mac: 'aa'),
        const BettercapHost(mac: 'bb', ipv4: 'no-ip'),
        const BettercapHost(mac: 'cc', ipv4: '256.1.1.1'),
        const BettercapHost(mac: 'ab'),
      ];

      final sorted = BettercapHost.sorted(hosts);

      expect(sorted.map((host) => host.mac), [
        '09',
        '10',
        'aa',
        'ab',
        'bb',
        'cc',
      ]);
      expect(hosts.first.mac, '10');
    });

    test('desempata por MAC y expone compare', () {
      const a = BettercapHost(mac: 'aa', ipv4: '10.0.0.1');
      const b = BettercapHost(mac: 'bb', ipv4: '10.0.0.1');
      const noneA = BettercapHost(mac: 'aa');
      const noneB = BettercapHost(mac: 'bb');

      expect(BettercapHost.compare(a, b), lessThan(0));
      expect(BettercapHost.compare(b, a), greaterThan(0));
      expect(BettercapHost.compare(a, a), 0);
      expect(BettercapHost.compare(a, noneA), -1);
      expect(BettercapHost.compare(noneA, a), 1);
      expect(BettercapHost.compare(noneA, noneB), lessThan(0));
    });

    test('compara por valor incluyendo meta', () {
      const a = BettercapHost(mac: 'aa', meta: {'modelo': 'x'});
      const b = BettercapHost(mac: 'aa', meta: {'modelo': 'x'});
      const c = BettercapHost(mac: 'aa', meta: {'modelo': 'y'});

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
    });
  });

  group('BettercapRunTarget', () {
    test('congela un host en el snapshot', () {
      final target = BettercapRunTarget.fromHost(
        const BettercapHost(
          mac: 'aa:bb:cc:dd:ee:ff',
          ipv4: '192.168.1.23',
          hostname: 'impresora',
        ),
      );

      expect(target.mac, 'aa:bb:cc:dd:ee:ff');
      expect(target.ipv4, '192.168.1.23');
      expect(target.hostname, 'impresora');
      expect(target.toJson(), {
        'mac': 'aa:bb:cc:dd:ee:ff',
        'ipv4': '192.168.1.23',
        'hostname': 'impresora',
      });
      expect(BettercapRunTarget.fromJson(target.toJson()), target);
    });

    test('tolera hosts sin IPv4 o hostname', () {
      final target = BettercapRunTarget.fromHost(
        const BettercapHost(mac: 'aa'),
      );

      expect(target.ipv4, '');
      expect(target.hostname, '');
    });

    test('parsea JSON y normaliza la MAC', () {
      final target = BettercapRunTarget.fromJson(
        '{"mac":"AA:BB:CC:DD:EE:FF","ipv4":"10.0.0.5"}',
      )!;

      expect(target.mac, 'aa:bb:cc:dd:ee:ff');
      expect(target.hostname, '');
    });

    test('rechaza entradas inválidas', () {
      expect(BettercapRunTarget.fromJson(null), isNull);
      expect(BettercapRunTarget.fromJson('no-json'), isNull);
      expect(BettercapRunTarget.fromJson({}), isNull);
      expect(BettercapRunTarget.fromJson({'mac': 'aa'}), isNull);
      expect(BettercapRunTarget.fromJson({'ipv4': '10.0.0.5'}), isNull);
    });

    test('compara por valor', () {
      const a = BettercapRunTarget(mac: 'aa', ipv4: '10.0.0.1', hostname: '');
      const b = BettercapRunTarget(mac: 'aa', ipv4: '10.0.0.1', hostname: '');

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.props, ['aa', '10.0.0.1', '']);
      expect(
        a,
        isNot(
          const BettercapRunTarget(mac: 'bb', ipv4: '10.0.0.1', hostname: ''),
        ),
      );
    });
  });
}
