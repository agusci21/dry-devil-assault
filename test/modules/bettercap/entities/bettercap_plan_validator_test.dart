import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_validator.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import 'bettercap_fixtures.dart';

void main() {
  group('BettercapPlanValidator', () {
    BettercapPlanValidationInput input({
      BettercapPlanDraft? draft,
      List<BettercapHost>? hosts,
      bool implicitTargets = false,
      List<BettercapInterface>? interfaces,
      Set<int> busyPorts = const {},
      bool gatewayAvailable = true,
      bool engineReady = true,
      String? gatewayIpv4,
      DateTime? now,
      Random? random,
    }) {
      return BettercapPlanValidationInput(
        draft: draft ?? testDraft(),
        hosts: hosts ?? [testHost()],
        implicitTargets: implicitTargets,
        availableInterfaces: interfaces ?? [testInterface()],
        busyPorts: busyPorts,
        gatewayAvailable: gatewayAvailable,
        engineReady: engineReady,
        gatewayIpv4: gatewayIpv4,
        now: now ?? DateTime(2026, 10, 30, 12),
        random: random ?? Random(7),
      );
    }

    List<BettercapHost> manyHosts(int count) {
      return [
        for (var index = 0; index < count; index++)
          testHost(
            mac: 'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}',
            ipv4: '192.168.1.${index + 1}',
            hostname: 'host-$index',
          ),
      ];
    }

    BettercapPlanValidationResult validate(BettercapPlanValidationInput value) {
      return BettercapPlanValidator.validate(value);
    }

    test('un plan válido produce un plan con id y contexto resueltos', () {
      final result = validate(
        input(
          hosts: [testHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20')],
          gatewayIpv4: '192.168.1.1',
        ),
      );

      expect(result.isValid, isTrue);
      expect(result.errors, isEmpty);
      expect(result.codes, isEmpty);
      expect(result.plan, isNotNull);
      final plan = result.plan!;
      expect(plan.id, matches(RegExp(r'^\d{8}-\d{6}-[0-9a-f]{4}$')));
      expect(plan.createdAt, DateTime(2026, 10, 30, 12));
      expect(plan.interfaceName, 'eth0');
      expect(plan.interfaceIpv4, '192.168.1.10');
      expect(plan.gatewayIpv4, '192.168.1.1');
      expect(plan.targets, hasLength(1));
      expect(plan.durationMinutes, 5);
      expect(plan.techniqueIds, ['arp.spoof']);
    });

    test('el id es determinista con reloj y random fijos', () {
      final first = validate(input(random: Random(3))).plan!;
      final second = validate(input(random: Random(3))).plan!;
      expect(first.id, second.id);
      expect(first, second);
    });

    test('motor no listo', () {
      final result = validate(input(engineReady: false));
      expect(result.plan, isNull);
      expect(result.isValid, isFalse);
      expect(result.codes, contains(BettercapValidationCodes.engineNotReady));
      expect(result.errors.first, isA<InvalidOperation>());
    });

    test('interfaz ausente, desconocida o sin IPv4', () {
      expect(
        validate(input(draft: testDraft(interfaceName: null))).codes,
        contains(BettercapValidationCodes.invalidInterface),
      );
      expect(
        validate(input(draft: testDraft(interfaceName: ' '))).codes,
        contains(BettercapValidationCodes.invalidInterface),
      );
      expect(
        validate(input(draft: testDraft(interfaceName: 'wlan0'))).codes,
        contains(BettercapValidationCodes.invalidInterface),
      );
      expect(
        validate(input(interfaces: [testInterface(ipv4: 'sin-ip')])).codes,
        contains(BettercapValidationCodes.invalidInterface),
      );
      expect(
        validate(input(interfaces: [testInterface(ipv4: '999.1.1.1')])).codes,
        contains(BettercapValidationCodes.invalidInterface),
      );
    });

    test('objetivos vacíos, máximos y bordes 16/17', () {
      expect(
        validate(input(hosts: [])).codes,
        contains(BettercapValidationCodes.targetsEmpty),
      );
      expect(validate(input(hosts: manyHosts(16))).isValid, isTrue);
      final overflow = validate(input(hosts: manyHosts(17)));
      expect(overflow.isValid, isFalse);
      expect(overflow.codes, contains(BettercapValidationCodes.targetsMax));
    });

    test('implicitTargets omite el tope de objetivos', () {
      final hosts = manyHosts(17);

      final implicit = validate(input(hosts: hosts, implicitTargets: true));
      expect(implicit.isValid, isTrue);
      expect(
        implicit.codes,
        isNot(contains(BettercapValidationCodes.targetsMax)),
      );

      final explicit = validate(input(hosts: hosts));
      expect(explicit.isValid, isFalse);
      expect(explicit.codes, contains(BettercapValidationCodes.targetsMax));

      final empty = validate(input(hosts: [], implicitTargets: true));
      expect(empty.codes, contains(BettercapValidationCodes.targetsEmpty));
      expect(
        empty.codes,
        isNot(contains(BettercapValidationCodes.targetsMax)),
      );
    });

    test('objetivos inválidos o duplicados', () {
      expect(
        validate(input(hosts: [testHost(ipv4: null)])).codes,
        contains(BettercapValidationCodes.targetStale),
      );
      expect(
        validate(input(hosts: [testHost(ipv4: '192.168.1.999')])).codes,
        contains(BettercapValidationCodes.targetStale),
      );
      expect(
        validate(
          input(
            hosts: [
              testHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
              testHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.21'),
            ],
          ),
        ).codes,
        contains(BettercapValidationCodes.targetDuplicate),
      );
      expect(
        validate(
          input(
            hosts: [
              testHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
              testHost(mac: 'aa:bb:cc:dd:ee:02', ipv4: '192.168.1.20'),
            ],
          ),
        ).codes,
        contains(BettercapValidationCodes.targetDuplicate),
      );
    });

    test('duración y técnicas', () {
      expect(
        validate(input(draft: testDraft(durationMinutes: 0))).codes,
        contains(BettercapValidationCodes.durationInvalid),
      );
      expect(
        validate(input(draft: testDraft(durationMinutes: 31))).codes,
        contains(BettercapValidationCodes.durationInvalid),
      );
      expect(
        validate(input(draft: testDraft(durationMinutes: 30))).isValid,
        isTrue,
      );
      expect(
        validate(input(draft: testDraft(techniques: const {}))).codes,
        contains(BettercapValidationCodes.techniquesEmpty),
      );
    });

    test('dominios DNS vacíos, inválidos o excesivos', () {
      final base = testDraft(techniques: const {BettercapTechnique.dnsSpoof});
      expect(
        validate(
          input(
            draft: base.copyWith(dns: const DnsSpoofOptions(domains: [])),
          ),
        ).codes,
        contains(BettercapValidationCodes.dnsDomainsEmpty),
      );
      final invalid = validate(
        input(
          draft: base.copyWith(
            dns: const DnsSpoofOptions(domains: ['evil.test']),
          ),
        ),
      );
      expect(
        invalid.codes,
        contains(BettercapValidationCodes.dnsDomainInvalid),
      );
      expect(invalid.codes, contains(BettercapValidationCodes.dnsDomainsEmpty));
      expect(
        validate(
          input(
            draft: base.copyWith(
              dns: const DnsSpoofOptions(
                domains: ['lab.test', 'lab.test', 'lab.test', 'lab.test'],
              ),
            ),
          ),
        ).codes,
        contains(BettercapValidationCodes.dnsDomainsInvalid),
      );
    });

    test('gateway requerido por ARP y por DNS', () {
      final arp = validate(input(gatewayAvailable: false));
      expect(arp.codes, contains(BettercapValidationCodes.gatewayUnavailable));

      final dns = validate(
        input(
          gatewayAvailable: false,
          draft: testDraft(
            techniques: const {BettercapTechnique.dnsSpoof},
            dns: const DnsSpoofOptions(addressMode: AddressMode.gateway),
          ),
        ),
      );
      expect(dns.codes, contains(BettercapValidationCodes.gatewayUnavailable));

      final duplicated = validate(
        input(
          gatewayAvailable: false,
          draft: testDraft(
            techniques: const {
              BettercapTechnique.arpSpoof,
              BettercapTechnique.dnsSpoof,
            },
            dns: const DnsSpoofOptions(addressMode: AddressMode.gateway),
          ),
        ),
      );
      expect(
        duplicated.codes.where(
          (code) => code == BettercapValidationCodes.gatewayUnavailable,
        ),
        hasLength(1),
      );
    });

    test('gateway requerido por ARP ban', () {
      final draft = testDraft(
        techniques: const {
          BettercapTechnique.arpBan,
          BettercapTechnique.netSniff,
        },
      );

      final withoutGateway = validate(
        input(draft: draft, gatewayAvailable: false),
      );
      expect(withoutGateway.isValid, isFalse);
      expect(withoutGateway.codes, [
        BettercapValidationCodes.gatewayUnavailable,
      ]);

      final withGateway = validate(input(draft: draft));
      expect(withGateway.isValid, isTrue);
      expect(withGateway.plan!.techniqueIds, ['arp.ban', 'net.sniff']);
    });

    test('puertos de proxy inválidos, ocupados y repetidos', () {
      final proxies = testDraft(
        techniques: const {
          BettercapTechnique.httpProxy,
          BettercapTechnique.httpsProxy,
        },
      );
      expect(
        validate(
          input(draft: proxies.copyWith(http: const ProxyOptions(port: 9999))),
        ).codes,
        contains(BettercapValidationCodes.proxyPortInvalid),
      );

      final busy = validate(input(draft: proxies, busyPorts: {8080}));
      expect(busy.codes, contains(BettercapValidationCodes.proxyPortBusy));
      expect(
        busy.errors.firstWhere((error) => error.code == 'proxy_port_busy'),
        isA<CouldNotExecute>(),
      );
      expect(
        (busy.errors.firstWhere(
          (error) => error.code == 'proxy_port_busy',
        ) as CouldNotExecute).details,
        '8080',
      );
      expect(
        validate(input(draft: proxies, busyPorts: {8083})).codes,
        contains(BettercapValidationCodes.proxyPortBusy),
      );

      final same = validate(
        input(
          draft: proxies.copyWith(
            http: const ProxyOptions(port: 8082),
            https: const ProxyOptions(port: 8082),
          ),
        ),
      );
      expect(same.codes, contains(BettercapValidationCodes.proxySamePort));
    });

    test('el plan válido ordena objetivos y conserva parámetros', () {
      final result = validate(
        input(
          hosts: [
            testHost(mac: 'aa:bb:cc:dd:ee:03', ipv4: '192.168.1.40'),
            testHost(mac: 'aa:bb:cc:dd:ee:02', ipv4: '192.168.1.30'),
          ],
          draft: testDraft(
            techniques: const {
              BettercapTechnique.httpsProxy,
              BettercapTechnique.httpProxy,
            },
            exportEvents: true,
            http: const ProxyOptions(port: 8082, redirect: true),
            https: const ProxyOptions(port: 8084, sslstrip: true),
          ),
        ),
      );
      expect(result.isValid, isTrue);
      final plan = result.plan!;
      expect(plan.targets.map((target) => target.ipv4), [
        '192.168.1.30',
        '192.168.1.40',
      ]);
      expect(plan.techniqueIds, ['http.proxy', 'https.proxy']);
      expect(plan.exportEvents, isTrue);
      expect(plan.http.port, 8082);
      expect(plan.https.port, 8084);
    });

    test('la entrada y el resultado se comparan por valor', () {
      final now = DateTime(2026, 10, 30, 12);
      final random = Random(7);
      final firstInput = input(now: now, random: random);
      final secondInput = input(now: now, random: random);

      expect(firstInput, secondInput);
      expect(firstInput.props, secondInput.props);
      expect(firstInput, isNot(input(now: now, random: Random(8))));
      expect(
        firstInput,
        isNot(input(now: now, random: random, implicitTargets: true)),
      );
      expect(
        input(now: now, random: random, implicitTargets: true).props,
        isNot(firstInput.props),
      );

      final first = validate(firstInput);
      final second = BettercapPlanValidationResult.valid(first.plan!);
      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first.codes, isEmpty);

      final invalidFirst = validate(input(now: now, random: random, hosts: []));
      final invalidSecond = validate(
        input(now: now, random: random, hosts: []),
      );
      expect(invalidFirst, invalidSecond);
      expect(invalidFirst.codes, [BettercapValidationCodes.targetsEmpty]);
    });
  });
}
