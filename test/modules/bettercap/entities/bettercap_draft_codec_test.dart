import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_draft_codec.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

void main() {
  group('BettercapDraftCodec', () {
    final draft = BettercapPlanDraft(
      interfaceName: 'wlan0',
      durationMinutes: 12,
      techniques: const {
        BettercapTechnique.dnsSpoof,
        BettercapTechnique.arpSpoof,
      },
      arp: const ArpSpoofOptions(
        fullDuplex: false,
        internal: true,
        intervalMs: 500,
      ),
      sniff: const NetSniffOptions(
        verbose: true,
        local: true,
        filter: 'udp port 53',
        savePcap: true,
      ),
      dns: const DnsSpoofOptions(
        domains: ['lab.test', 'wpad.lab'],
        addressMode: AddressMode.gateway,
        all: true,
        ttl: 64,
      ),
      http: const ProxyOptions(port: 8082, redirect: true),
      https: const ProxyOptions(port: 8084, sslstrip: true),
      exportEvents: true,
    );

    test('roundtrip completo', () {
      final encoded = BettercapDraftCodec.encode(draft);
      expect(BettercapDraftCodec.decode(encoded), draft);
      expect(BettercapDraftCodec.decode(jsonEncode(encoded)), draft);
    });

    test('nunca persiste secretos ni estado de sesión', () {
      final encoded = BettercapDraftCodec.encode(draft);
      final keys = encoded.keys.toSet();
      expect(keys, isNot(contains('consent')));
      expect(keys, isNot(contains('labMode')));
      expect(keys, isNot(contains('lab_mode')));
      expect(keys, isNot(contains('targets')));
      expect(keys, isNot(contains('credentials')));
      expect(encoded['schema_version'], BettercapDraftCodec.schemaVersion);
      expect(BettercapDraftCodec.settingsKey, 'config');
      expect(BettercapDraftCodec.boxName, 'bettercap_settings');
    });

    test('devuelve null ante corrupción o versión desconocida', () {
      expect(BettercapDraftCodec.decode(null), isNull);
      expect(BettercapDraftCodec.decode('no-json'), isNull);
      expect(BettercapDraftCodec.decode('[]'), isNull);
      expect(BettercapDraftCodec.decode({'schema_version': 4}), isNull);
    });

    test('tolera campos corruptos y vuelve a defaults válidos', () {
      final decoded = BettercapDraftCodec.decode({
        'interface_name': '  ',
        'duration_minutes': 99,
        'techniques': ['arp.spoof', 'inventada', 7],
        'arp': {'full_duplex': 'true', 'internal': 'false', 'interval_ms': 123},
        'sniff': {'filter': 'script malicioso', 'save_pcap': 'true'},
        'dns': {
          'domains': ['wpad.lab', 'evil.test', 'lab.test', 'wpad.lab'],
          'address_mode': 'otro',
          'all': 'false',
          'ttl': 12,
        },
        'http': {'port': 9999, 'redirect': 'true'},
        'https': {'port': 8080},
        'export_events': 'true',
      });

      expect(decoded, isNotNull);
      expect(decoded!.interfaceName, isNull);
      expect(decoded.durationMinutes, 0);
      expect(decoded.techniques, {BettercapTechnique.arpSpoof});
      expect(decoded.arp.fullDuplex, isTrue);
      expect(decoded.arp.internal, isTrue);
      expect(decoded.arp.intervalMs, 1000);
      expect(decoded.sniff.filter, '');
      expect(decoded.sniff.savePcap, isTrue);
      expect(decoded.dns.domains, ['lab.test', 'wpad.lab']);
      expect(decoded.dns.addressMode, AddressMode.iface);
      expect(decoded.dns.all, isFalse);
      expect(decoded.dns.ttl, 1024);
      expect(decoded.http.port, 8080);
      expect(decoded.http.redirect, isTrue);
      expect(decoded.https.port, 8083);
      expect(decoded.exportEvents, isTrue);
    });

    test('acepta schemas sin versión, intervalo nulo y listas ausentes', () {
      final decoded = BettercapDraftCodec.decode({
        'duration_minutes': 1,
        'arp': {'interval_ms': null},
        'dns': {'domains': 'no-es-lista'},
        'sniff': {'filter': 'not arp'},
      });
      expect(decoded, isNotNull);
      expect(decoded!.durationMinutes, 0);
      expect(decoded.arp.intervalMs, isNull);
      expect(decoded.dns.domains, ['lab.test']);
      expect(decoded.sniff.filter, 'not arp');
    });

    test('respeta el orden fijo de los dominios y limita a tres', () {
      final decoded = BettercapDraftCodec.decode({
        'dns': {
          'domains': ['wpad.lab', 'drydevil.lab', 'lab.test'],
        },
      });
      expect(decoded!.dns.domains, ['lab.test', 'drydevil.lab', 'wpad.lab']);
    });

    test('una lista de dominios vacía restaura el default', () {
      final decoded = BettercapDraftCodec.decode({
        'dns': {'domains': <String>[]},
      });
      expect(decoded!.dns.domains, ['lab.test']);
    });

    test('defaults completos cuando el mapa está vacío', () {
      final decoded = BettercapDraftCodec.decode(<String, Object?>{});
      expect(decoded, isNotNull);
      expect(decoded!.interfaceName, isNull);
      expect(decoded.techniques, isEmpty);
      expect(decoded.sniff.filter, '');
      expect(decoded.arp.intervalMs, 1000);
      expect(decoded.http, ProxyOptions.httpDefaults);
      expect(decoded.https, ProxyOptions.httpsDefaults);
    });
  });
}
