import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import 'bettercap_fixtures.dart';

void main() {
  group('BettercapTechnique', () {
    test('expone id, etiqueta y descripción', () {
      expect(BettercapTechnique.arpSpoof.id, 'arp.spoof');
      expect(BettercapTechnique.arpSpoof.label, 'ARP spoof');
      expect(BettercapTechnique.arpSpoof.description, isNotEmpty);
      expect(BettercapTechnique.arpBan.id, 'arp.ban');
      expect(BettercapTechnique.arpBan.label, 'ARP ban');
      expect(BettercapTechnique.arpBan.description, contains('Corta'));
      expect(BettercapTechnique.arpBan.wireName, 'arpBan');
      expect(BettercapTechnique.values, hasLength(6));
    });

    test('isDangerous y requiresGateway solo para las técnicas ARP', () {
      expect(BettercapTechnique.arpSpoof.isDangerous, isTrue);
      expect(BettercapTechnique.arpBan.isDangerous, isTrue);
      expect(BettercapTechnique.arpSpoof.requiresGateway, isTrue);
      expect(BettercapTechnique.arpBan.requiresGateway, isTrue);
      for (final technique in [
        BettercapTechnique.netSniff,
        BettercapTechnique.dnsSpoof,
        BettercapTechnique.httpProxy,
        BettercapTechnique.httpsProxy,
      ]) {
        expect(technique.isDangerous, isFalse);
        expect(technique.requiresGateway, isFalse);
      }
    });

    test('parsea por id de módulo o nombre de enum', () {
      expect(
        BettercapTechnique.fromId('arp.spoof'),
        BettercapTechnique.arpSpoof,
      );
      expect(BettercapTechnique.fromId('arp.ban'), BettercapTechnique.arpBan);
      expect(BettercapTechnique.fromId('ARP.BAN'), BettercapTechnique.arpBan);
      expect(
        BettercapTechnique.fromId(' DNSSPOOF '),
        BettercapTechnique.dnsSpoof,
      );
      expect(
        BettercapTechnique.fromId('http.proxy'),
        BettercapTechnique.httpProxy,
      );
      expect(BettercapTechnique.fromId('nope'), isNull);
      expect(BettercapTechnique.fromId(null), isNull);
      expect(BettercapTechnique.fromId(''), isNull);
    });

    test('parsea colecciones y ordena de forma declarada', () {
      final parsed = BettercapTechnique.parseAll([
        'dns.spoof',
        'arpSpoof',
        'arp.ban',
        'desconocida',
        null,
        42,
      ]);
      expect(parsed, {
        BettercapTechnique.arpSpoof,
        BettercapTechnique.arpBan,
        BettercapTechnique.dnsSpoof,
      });
      expect(BettercapTechnique.parseAll(null), isEmpty);
      expect(
        BettercapTechnique.ordered({
          BettercapTechnique.httpsProxy,
          BettercapTechnique.arpBan,
          BettercapTechnique.arpSpoof,
          BettercapTechnique.netSniff,
        }),
        [
          BettercapTechnique.arpSpoof,
          BettercapTechnique.arpBan,
          BettercapTechnique.netSniff,
          BettercapTechnique.httpsProxy,
        ],
      );
      expect(
        BettercapTechnique.idsOf({
          BettercapTechnique.dnsSpoof,
          BettercapTechnique.arpBan,
          BettercapTechnique.arpSpoof,
        }),
        ['arp.spoof', 'arp.ban', 'dns.spoof'],
      );
    });
  });

  group('ArpSpoofOptions', () {
    test('defaults del spec', () {
      const options = ArpSpoofOptions();
      expect(options.fullDuplex, isTrue);
      expect(options.internal, isTrue);
      expect(options.intervalMs, 1000);
      expect(ArpSpoofOptions.intervalPresets, [250, 500, 1000, 2000, 3000]);
    });

    test('copyWith permite quitar el intervalo', () {
      const options = ArpSpoofOptions();
      final changed = options.copyWith(fullDuplex: false, internal: true);
      expect(changed.fullDuplex, isFalse);
      expect(changed.internal, isTrue);
      expect(changed.intervalMs, 1000);
      expect(changed.copyWith(intervalMs: 500).intervalMs, 500);
      expect(changed.copyWith(intervalMs: null).intervalMs, isNull);
      expect(options.copyWith(), options);
    });
  });

  group('NetSniffOptions', () {
    test('defaults y copyWith', () {
      const options = NetSniffOptions();
      expect(options.verbose, isFalse);
      expect(options.local, isFalse);
      expect(options.filter, '');
      expect(options.savePcap, isFalse);
      expect(NetSniffOptions.filterPresets, contains('not arp'));

      final changed = options.copyWith(
        verbose: true,
        local: true,
        filter: 'tcp',
        savePcap: true,
      );
      expect(changed, isNot(options));
      expect(changed.filter, 'tcp');
      expect(changed.copyWith(), changed);
    });
  });

  group('DnsSpoofOptions', () {
    test('defaults y normalización de presets', () {
      const options = DnsSpoofOptions();
      expect(options.domains, ['lab.test']);
      expect(options.addressMode, AddressMode.iface);
      expect(options.all, isFalse);
      expect(options.ttl, 1024);
      expect(DnsSpoofOptions.ttlPresets, [64, 1024]);
      expect(DnsDomainPresets.values, ['lab.test', 'drydevil.lab', 'wpad.lab']);
      expect(DnsDomainPresets.isAllowed('wpad.lab'), isTrue);
      expect(DnsDomainPresets.isAllowed('evil.test'), isFalse);
      expect(DnsDomainPresets.ordered(['wpad.lab', 'lab.test']), [
        'lab.test',
        'wpad.lab',
      ]);
    });

    test('copyWith reemplaza cada campo', () {
      const options = DnsSpoofOptions();
      final changed = options.copyWith(
        domains: const ['drydevil.lab'],
        addressMode: AddressMode.gateway,
        all: true,
        ttl: 64,
      );
      expect(changed.domains, ['drydevil.lab']);
      expect(changed.addressMode, AddressMode.gateway);
      expect(changed.all, isTrue);
      expect(changed.ttl, 64);
      expect(changed.copyWith(), changed);
    });

    test('AddressMode parsea ids y nombres', () {
      expect(AddressMode.fromId('iface'), AddressMode.iface);
      expect(AddressMode.fromId('GATEWAY'), AddressMode.gateway);
      expect(AddressMode.fromId('target'), AddressMode.target);
      expect(AddressMode.fromId('otro'), isNull);
      expect(AddressMode.fromId(null), isNull);
      expect(AddressMode.fromId(' '), isNull);
      expect(AddressMode.iface.label, 'Interfaz');
    });
  });

  group('ProxyOptions', () {
    test('defaults HTTP y HTTPS', () {
      expect(ProxyOptions.httpDefaults.port, 8080);
      expect(ProxyOptions.httpDefaults.redirect, isFalse);
      expect(ProxyOptions.httpDefaults.sslstrip, isFalse);
      expect(ProxyOptions.httpsDefaults.port, 8083);
      expect(ProxyOptions.httpPorts, [8080, 8082]);
      expect(ProxyOptions.httpsPorts, [8083, 8084]);
    });

    test('copyWith reemplaza solo lo indicado', () {
      const options = ProxyOptions();
      final changed = options.copyWith(
        port: 8082,
        redirect: true,
        sslstrip: true,
      );
      expect(changed.port, 8082);
      expect(changed.redirect, isTrue);
      expect(changed.sslstrip, isTrue);
      expect(options.copyWith(), options);
    });
  });

  group('BettercapExceptionTexts', () {
    test('mapea códigos conocidos y cae en el fallback', () {
      expect(
        BettercapExceptionTexts.textFor('bettercap_unavailable'),
        'Bettercap no está instalado',
      );
      expect(
        BettercapExceptionTexts.textFor('targets_max'),
        'Máximo 16 objetivos',
      );
      expect(BettercapExceptionTexts.textFor('engine_orphan'), isNotEmpty);
      expect(
        BettercapExceptionTexts.textFor('nope'),
        BettercapExceptionTexts.fallback,
      );
      expect(
        BettercapExceptionTexts.textFor(null),
        BettercapExceptionTexts.fallback,
      );
      expect(
        BettercapExceptionTexts.textForError(
          const InvalidOperation('engine_not_ready'),
        ),
        'Inicia el motor antes de ejecutar un plan',
      );
      expect(
        BettercapExceptionTexts.textForError(const NotFound('desconocido')),
        BettercapExceptionTexts.fallback,
      );
    });
  });

  group('fixtures', () {
    test('el host de prueba expone sus campos', () {
      final host = testHost();
      expect(host.mac, 'aa:bb:cc:dd:ee:01');
      expect(host.ipv4, '192.168.1.20');
      expect(testInterface().cidr, '192.168.1.10/24');
    });
  });
}
