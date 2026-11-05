import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import 'bettercap_fixtures.dart';

void main() {
  group('BettercapPlan', () {
    test('ordena objetivos por IPv4 y expone ids deterministas', () {
      final plan = testPlan(
        techniques: {
          BettercapTechnique.httpsProxy,
          BettercapTechnique.arpSpoof,
        },
      );

      expect(plan.targets.map((target) => target.ipv4), [
        '192.168.1.20',
        '192.168.1.30',
      ]);
      expect(plan.targetIps, '192.168.1.20,192.168.1.30');
      expect(plan.orderedTechniques, [
        BettercapTechnique.arpSpoof,
        BettercapTechnique.httpsProxy,
      ]);
      expect(plan.techniqueIds, ['arp.spoof', 'https.proxy']);
      expect(plan.hasTechnique(BettercapTechnique.arpSpoof), isTrue);
      expect(plan.hasTechnique(BettercapTechnique.dnsSpoof), isFalse);
    });

    test('ordena objetivos sin IPv4 al final', () {
      final plan = testPlan(
        targets: [
          const BettercapRunTarget(
            mac: 'aa:bb:cc:dd:ee:03',
            ipv4: '',
            hostname: '',
          ),
          const BettercapRunTarget(
            mac: 'aa:bb:cc:dd:ee:04',
            ipv4: '192.168.1.9',
            hostname: '',
          ),
        ],
      );
      expect(plan.targets.first.ipv4, '192.168.1.9');
      expect(plan.targets.last.ipv4, '');
    });

    test('ordena objetivos sin IPv4 por MAC', () {
      final plan = testPlan(
        targets: [
          const BettercapRunTarget(
            mac: 'aa:bb:cc:dd:ee:09',
            ipv4: '',
            hostname: '',
          ),
          const BettercapRunTarget(
            mac: 'aa:bb:cc:dd:ee:02',
            ipv4: '',
            hostname: '',
          ),
        ],
      );

      expect(plan.targets.map((target) => target.mac), [
        'aa:bb:cc:dd:ee:02',
        'aa:bb:cc:dd:ee:09',
      ]);
    });

    test('ordena IPv4 válidas antes que las que no lo son', () {
      final plan = testPlan(
        targets: [
          const BettercapRunTarget(
            mac: 'aa:bb:cc:dd:ee:01',
            ipv4: '192.168.1.9',
            hostname: '',
          ),
          const BettercapRunTarget(
            mac: 'aa:bb:cc:dd:ee:01',
            ipv4: 'sin-ip',
            hostname: '',
          ),
        ],
      );

      expect(plan.targets.first.ipv4, '192.168.1.9');
      expect(plan.targets.last.ipv4, 'sin-ip');
    });

    test('copyWith reemplaza solo lo indicado y compara por valor', () {
      final plan = testPlan();
      final copy = plan.copyWith();
      expect(copy, plan);
      expect(copy.hashCode, plan.hashCode);
      expect(copy.props, plan.props);

      final changed = plan.copyWith(
        id: 'otro',
        interfaceName: 'wlan0',
        durationMinutes: 10,
        techniques: const {BettercapTechnique.netSniff},
        arp: const ArpSpoofOptions(fullDuplex: false),
        sniff: const NetSniffOptions(verbose: true),
        dns: const DnsSpoofOptions(ttl: 64),
        http: const ProxyOptions(port: 8082),
        https: const ProxyOptions(port: 8084),
        exportEvents: true,
        createdAt: DateTime(2026),
        interfaceIpv4: '10.0.0.2',
        gatewayIpv4: '10.0.0.1',
      );
      expect(changed.id, 'otro');
      expect(changed.interfaceName, 'wlan0');
      expect(changed.durationMinutes, 10);
      expect(changed.techniqueIds, ['net.sniff']);
      expect(changed.arp.fullDuplex, isFalse);
      expect(changed.sniff.verbose, isTrue);
      expect(changed.dns.ttl, 64);
      expect(changed.http.port, 8082);
      expect(changed.https.port, 8084);
      expect(changed.exportEvents, isTrue);
      expect(changed.createdAt, DateTime(2026));
      expect(changed.interfaceIpv4, '10.0.0.2');
      expect(changed.gatewayIpv4, '10.0.0.1');
      expect(changed, isNot(plan));
    });

    test('targets queda inmutable', () {
      final plan = testPlan();
      expect(
        () => plan.targets.add(
          const BettercapRunTarget(mac: 'x', ipv4: '1.1.1.1', hostname: ''),
        ),
        throwsUnsupportedError,
      );
    });
  });

  group('BettercapPlanDraft', () {
    test('defaults de sesión', () {
      const draft = BettercapPlanDraft();
      expect(draft.interfaceName, isNull);
      expect(draft.durationMinutes, 0);
      expect(draft.techniques, isEmpty);
      expect(draft.exportEvents, isFalse);
      expect(draft.http.port, 8080);
      expect(draft.https.port, 8083);
    });

    test('copyWith permite limpiar la interfaz', () {
      final draft = testDraft();
      expect(draft.copyWith(), draft);
      expect(draft.copyWith(interfaceName: null).interfaceName, isNull);
      final changed = draft.copyWith(
        interfaceName: 'wlan0',
        durationMinutes: 30,
        exportEvents: true,
      );
      expect(changed.interfaceName, 'wlan0');
      expect(changed.durationMinutes, 30);
      expect(changed.exportEvents, isTrue);
      expect(changed, isNot(draft));
    });

    test('toggleTechnique agrega y quita sin mutar el set original', () {
      final draft = testDraft(techniques: const {BettercapTechnique.arpSpoof});
      final added = draft.toggleTechnique(BettercapTechnique.dnsSpoof);
      expect(added.isSelected(BettercapTechnique.dnsSpoof), isTrue);
      expect(draft.isSelected(BettercapTechnique.dnsSpoof), isFalse);

      final removed = draft.toggleTechnique(BettercapTechnique.arpSpoof);
      expect(removed.techniques, isEmpty);
      expect(removed.isSelected(BettercapTechnique.arpSpoof), isFalse);
    });

    test('arpBan y arpSpoof son mutuamente excluyentes', () {
      final spoof = testDraft(techniques: const {BettercapTechnique.arpSpoof});

      final banned = spoof.toggleTechnique(BettercapTechnique.arpBan);
      expect(banned.isSelected(BettercapTechnique.arpBan), isTrue);
      expect(banned.isSelected(BettercapTechnique.arpSpoof), isFalse);

      final back = banned.toggleTechnique(BettercapTechnique.arpSpoof);
      expect(back.isSelected(BettercapTechnique.arpSpoof), isTrue);
      expect(back.isSelected(BettercapTechnique.arpBan), isFalse);

      final disabled = banned.toggleTechnique(BettercapTechnique.arpBan);
      expect(disabled.isSelected(BettercapTechnique.arpBan), isFalse);
      expect(disabled.isSelected(BettercapTechnique.arpSpoof), isFalse);
    });

    test('toggleTechnique conserva las demás técnicas', () {
      final draft = testDraft(
        techniques: const {
          BettercapTechnique.arpSpoof,
          BettercapTechnique.netSniff,
          BettercapTechnique.httpProxy,
        },
      );

      final toggled = draft.toggleTechnique(BettercapTechnique.arpBan);
      expect(BettercapTechnique.ordered(toggled.techniques), [
        BettercapTechnique.arpBan,
        BettercapTechnique.netSniff,
        BettercapTechnique.httpProxy,
      ]);
    });
  });
}
