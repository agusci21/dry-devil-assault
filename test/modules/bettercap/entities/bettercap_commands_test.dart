import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_commands.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import 'bettercap_fixtures.dart';

void main() {
  group('BettercapCommandBuilder', () {
    final allTechniques = {
      BettercapTechnique.arpSpoof,
      BettercapTechnique.netSniff,
      BettercapTechnique.dnsSpoof,
      BettercapTechnique.httpProxy,
      BettercapTechnique.httpsProxy,
    };

    final plan = testPlan(
      techniques: allTechniques,
      arp: const ArpSpoofOptions(fullDuplex: true, intervalMs: 1000),
      sniff: const NetSniffOptions(filter: 'not arp', savePcap: true),
      dns: const DnsSpoofOptions(
        domains: ['drydevil.lab', 'lab.test'],
        all: true,
      ),
      http: const ProxyOptions(port: 8080),
      https: const ProxyOptions(port: 8083),
    );

    test('golden de arranque exacto', () {
      expect(BettercapCommandBuilder.buildStart(plan), [
        'set targets 192.168.1.20,192.168.1.30',
        'net.recon on',
        'net.probe on',
        'set arp.spoof.targets 192.168.1.20,192.168.1.30',
        'set arp.spoof.internal true',
        'set arp.spoof.fullduplex true',
        'set arp.spoof.forwarding true',
        'set arp.spoof.skip_restore false',
        'set arp.spoof.whitelist 192.168.1.10',
        'set arp.spoof.interval 1000',
        'arp.spoof on',
        'set net.sniff.verbose false',
        'set net.sniff.local false',
        'set net.sniff.filter not arp',
        'net.sniff on',
        'set dns.spoof.domains lab.test,drydevil.lab',
        'set dns.spoof.address 192.168.1.10',
        'set dns.spoof.all true',
        'set dns.spoof.ttl 1024',
        'dns.spoof on',
        'set http.proxy.port 8080',
        'set http.proxy.redirect false',
        'set http.proxy.sslstrip false',
        'http.proxy on',
        'set https.proxy.port 8083',
        'set https.proxy.redirect false',
        'set https.proxy.sslstrip false',
        'https.proxy on',
      ]);
    });

    test('golden de parada exacto en orden inverso', () {
      expect(BettercapCommandBuilder.buildStop(plan), [
        'https.proxy off',
        'http.proxy off',
        'dns.spoof off',
        'net.sniff off',
        'arp.spoof off',
        'net.probe off',
        'net.recon off',
      ]);
    });

    test('la parada solo incluye módulos intentados', () {
      final arpOnly = testPlan();
      expect(BettercapCommandBuilder.buildStop(arpOnly), [
        'arp.spoof off',
        'net.probe off',
        'net.recon off',
      ]);
      final sleepOnly = testPlan(techniques: const {});
      expect(BettercapCommandBuilder.buildStop(sleepOnly), [
        'net.probe off',
        'net.recon off',
      ]);
    });

    test('golden de parada de arp.ban sin arp.spoof off', () {
      final ban = testPlan(techniques: const {BettercapTechnique.arpBan});
      final commands = BettercapCommandBuilder.buildStop(ban);
      expect(commands, ['arp.ban off', 'net.probe off', 'net.recon off']);
      expect(commands, isNot(contains('arp.spoof off')));
    });

    test('golden de arp.ban exacto', () {
      final ban = testPlan(
        techniques: const {BettercapTechnique.arpBan},
        arp: const ArpSpoofOptions(internal: true, intervalMs: 2000),
      );
      expect(BettercapCommandBuilder.buildArpBanCommands(ban), [
        'set arp.spoof.targets 192.168.1.20,192.168.1.30',
        'set arp.spoof.internal true',
        'set arp.spoof.fullduplex false',
        'set arp.spoof.forwarding false',
        'set arp.spoof.skip_restore false',
        'set arp.spoof.whitelist 192.168.1.10',
        'set arp.spoof.interval 2000',
        'arp.ban on',
      ]);
    });

    test('arp.ban omite el intervalo nulo', () {
      final ban = testPlan(
        techniques: const {BettercapTechnique.arpBan},
        arp: const ArpSpoofOptions(intervalMs: null),
      );
      final commands = BettercapCommandBuilder.buildArpBanCommands(ban);
      expect(
        commands.where(
          (command) => command.startsWith('set arp.spoof.interval'),
        ),
        isEmpty,
      );
      expect(commands.last, 'arp.ban on');
    });

    test('el arranque de arp.ban usa targets y el handler ban', () {
      final ban = testPlan(techniques: const {BettercapTechnique.arpBan});
      final commands = BettercapCommandBuilder.buildStart(ban);
      expect(commands.first, 'set targets 192.168.1.20,192.168.1.30');
      expect(commands, contains('arp.ban on'));
      expect(commands, isNot(contains('arp.spoof on')));
    });

    test('sin objetivos no emite set targets', () {
      final empty = testPlan(
        targets: const [],
        techniques: const {BettercapTechnique.arpBan},
      );
      expect(BettercapCommandBuilder.buildTargets(empty), isEmpty);
      expect(
        BettercapCommandBuilder.buildStart(empty)
            .where((command) => command.startsWith('set targets ')),
        isEmpty,
      );
    });

    test('targets y comandos de arp.ban son válidos', () {
      expect(
        BettercapCommandBuilder.isValidCommand(
          'set targets 192.168.1.20,192.168.1.30',
        ),
        isTrue,
      );
      final ban = testPlan(techniques: const {BettercapTechnique.arpBan});
      for (final command in [
        ...BettercapCommandBuilder.buildTargets(ban),
        ...BettercapCommandBuilder.buildArpBanCommands(ban),
      ]) {
        expect(BettercapCommandBuilder.isValidCommand(command), isTrue);
      }
    });

    test('setup y descubrimiento', () {
      expect(BettercapCommandBuilder.buildDiscovery(), [
        'net.recon on',
        'net.probe on',
      ]);
      expect(BettercapCommandBuilder.buildDiscoveryStop(), ['net.probe off']);
    });

    test('sondas de descubrimiento opcionales exactas y saneadas', () {
      final tuning = BettercapCommandBuilder.discoveryTuning();
      expect(tuning, <String>[
        'set net.probe.mdns true',
        'set net.probe.nbns true',
        'set net.probe.upnp true',
        'set net.probe.wsd true',
      ]);
      for (final command in tuning) {
        expect(BettercapCommandBuilder.sanitize(command), command);
      }
    });

    test('omite intervalo ARP nulo y usa el filtro ligero por defecto', () {
      final bare = testPlan(
        techniques: const {
          BettercapTechnique.arpSpoof,
          BettercapTechnique.netSniff,
        },
        arp: const ArpSpoofOptions(intervalMs: null),
        sniff: const NetSniffOptions(),
      );
      final commands = BettercapCommandBuilder.buildStart(bare);
      expect(
        commands.where(
          (command) => command.startsWith('set arp.spoof.interval'),
        ),
        isEmpty,
      );
      expect(
        commands.where((command) => command.startsWith('set net.sniff.filter')),
        ['set net.sniff.filter not arp'],
      );
      expect(
        commands.where((command) => command.startsWith('set net.sniff.output')),
        isEmpty,
      );
    });

    test('resuelve dns.spoof.address según el modo', () {
      final gateway = testPlan(
        techniques: const {BettercapTechnique.dnsSpoof},
        dns: const DnsSpoofOptions(addressMode: AddressMode.gateway),
      );
      expect(
        BettercapCommandBuilder.buildDnsCommands(gateway),
        contains('set dns.spoof.address 192.168.1.1'),
      );

      final target = testPlan(
        techniques: const {BettercapTechnique.dnsSpoof},
        dns: const DnsSpoofOptions(addressMode: AddressMode.target),
      );
      expect(
        BettercapCommandBuilder.buildDnsCommands(target),
        contains('set dns.spoof.address 192.168.1.20'),
      );

      final unresolved = testPlan(
        techniques: const {BettercapTechnique.dnsSpoof},
        interfaceIpv4: null,
      );
      expect(
        BettercapCommandBuilder.buildDnsCommands(unresolved),
        isNot(contains('set dns.spoof.address 192.168.1.10')),
      );
    });

    test('compone cada técnica por separado', () {
      expect(
        BettercapCommandBuilder.buildTechniqueCommands(
          plan,
          BettercapTechnique.httpProxy,
        ),
        BettercapCommandBuilder.buildHttpProxyCommands(plan),
      );
      expect(
        BettercapCommandBuilder.buildTechniqueCommands(
          plan,
          BettercapTechnique.httpsProxy,
        ),
        BettercapCommandBuilder.buildHttpsProxyCommands(plan),
      );
      expect(
        BettercapCommandBuilder.buildTechniqueCommands(
          plan,
          BettercapTechnique.netSniff,
        ),
        BettercapCommandBuilder.buildSniffCommands(plan),
      );
      expect(
        BettercapCommandBuilder.buildTechniqueCommands(
          plan,
          BettercapTechnique.dnsSpoof,
        ),
        BettercapCommandBuilder.buildDnsCommands(plan),
      );
      expect(
        BettercapCommandBuilder.buildTechniqueCommands(
          plan,
          BettercapTechnique.arpSpoof,
        ),
        BettercapCommandBuilder.buildArpCommands(plan),
      );
      final ban = testPlan(techniques: const {BettercapTechnique.arpBan});
      expect(
        BettercapCommandBuilder.buildTechniqueCommands(
          ban,
          BettercapTechnique.arpBan,
        ),
        BettercapCommandBuilder.buildArpBanCommands(ban),
      );
    });

    test('expone los comandos por instancia para la revisión', () {
      final builder = BettercapCommandBuilder(plan);
      expect(builder.startCommands, BettercapCommandBuilder.buildStart(plan));
      expect(builder.stopCommands, BettercapCommandBuilder.buildStop(plan));
      expect(
        BettercapCommandBuilder.captureDir,
        '/var/log/dry_devil/bettercap',
      );
    });

    test('todos los comandos generados son válidos', () {
      final ban = testPlan(techniques: const {BettercapTechnique.arpBan});
      for (final command in [
        ...BettercapCommandBuilder.buildStart(plan),
        ...BettercapCommandBuilder.buildStop(plan),
        ...BettercapCommandBuilder.buildStart(ban),
        ...BettercapCommandBuilder.buildStop(ban),
      ]) {
        expect(BettercapCommandBuilder.isValidCommand(command), isTrue);
      }
    });

    test('sanea comandos y rechaza separadores', () {
      expect(BettercapCommandBuilder.sanitize('arp.spoof on'), 'arp.spoof on');
      expect(
        BettercapCommandBuilder.sanitize('  arp.spoof on  '),
        'arp.spoof on',
      );
      expect(
        BettercapCommandBuilder.sanitize(
          'set net.sniff.filter tcp port 80 or tcp port 443',
        ),
        isNotNull,
      );
      expect(
        BettercapCommandBuilder.sanitize('arp.spoof on; rm -rf /'),
        isNull,
      );
      expect(
        BettercapCommandBuilder.sanitize('arp.spoof on\nnet.probe on'),
        isNull,
      );
      expect(
        BettercapCommandBuilder.sanitize('arp.spoof on\rnet.probe on'),
        isNull,
      );
      expect(BettercapCommandBuilder.sanitize('net.probe on\n'), isNull);
      expect(BettercapCommandBuilder.sanitize('Arp.spoof on'), isNull);
      expect(BettercapCommandBuilder.sanitize('   '), isNull);
      expect(BettercapCommandBuilder.sanitize(''), isNull);
      expect(BettercapCommandBuilder.sanitize('set x ${'a' * 201}'), isNull);
      expect(BettercapCommandBuilder.isValidCommand('arp.spoof on;'), isFalse);
    });
  });
}
