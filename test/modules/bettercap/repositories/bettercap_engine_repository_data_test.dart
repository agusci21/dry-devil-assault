import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_commands.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/ensure_discovery_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_hosts_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_modules_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/run_commands_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_plan_query.dart';
import 'package:flutter_test/flutter_test.dart';

import '../entities/bettercap_fixtures.dart';
import 'bettercap_engine_repository_test_helpers.dart';
import 'bettercap_engine_test_fakes.dart';

Map<String, Object?> _host(String mac, {String? ipv4}) {
  return <String, Object?>{'mac': mac, 'ipv4': ?ipv4};
}

void main() {
  group('readHosts', () {
    test('sin motor devuelve engine_not_ready', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final result = await h.repo.readHosts(const ReadBettercapHostsQuery());

      expect(result, isA<Failure<List<BettercapHost>>>());
      expect(result.errorOrNull!.code, 'engine_not_ready');
    });

    test('parsea una lista, ignora inválidos y ordena por IPv4', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiOk(<Object?>[
        <String, Object?>{'mac': 'aa:bb:cc:dd:ee:03', 'ipv4': '192.168.1.30'},
        <String, Object?>{'mac': 'aa:bb:cc:dd:ee:02', 'ipv4': '192.168.1.20'},
        'no es un host',
        <String, Object?>{'ipv4': '10.0.0.1'},
        <String, Object?>{'mac': 'aa:bb:cc:dd:ee:01'},
        <String, Object?>{'mac': 'aa:bb:cc:dd:ee:02', 'ipv4': '192.168.1.99'},
      ]);

      final hosts = (await h.repo.readHosts(const ReadBettercapHostsQuery()))
          .valueOrNull!;

      expect(hosts.map((host) => host.mac), <String>[
        'aa:bb:cc:dd:ee:03',
        'aa:bb:cc:dd:ee:02',
        'aa:bb:cc:dd:ee:01',
      ]);
      // La MAC es la clave: el último registro gana.
      expect(hosts[1].ipv4, '192.168.1.99');
    });

    for (final key in <String>['hosts', 'endpoints', 'lan']) {
      test('lee la lista dentro de la clave "$key"', () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        await h.start();
        h.api.getResults['lan'] = BettercapApiOk(<String, Object?>{
          key: <Object?>[
            _host('aa:bb:cc:dd:ee:02', ipv4: '192.168.1.20'),
            _host('aa:bb:cc:dd:ee:01', ipv4: '192.168.1.10'),
          ],
        });

        final hosts = (await h.repo.readHosts(const ReadBettercapHostsQuery()))
            .valueOrNull!;

        expect(hosts, hasLength(2));
        expect(hosts.first.mac, 'aa:bb:cc:dd:ee:01');
      });
    }

    test('lee un mapa de hosts dentro de la clave lan', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiOk(<String, Object?>{
        'lan': <String, Object?>{
          'uno': <String, Object?>{
            'mac': 'aa:bb:cc:dd:ee:01',
            'ipv4': '192.168.1.10',
          },
        },
      });

      final hosts = (await h.repo.readHosts(const ReadBettercapHostsQuery()))
          .valueOrNull!;

      expect(hosts.single.mac, 'aa:bb:cc:dd:ee:01');
    });

    test('lee un mapa directo cuyos valores son hosts', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiOk(<String, Object?>{
        'aa:bb:cc:dd:ee:02': <String, Object?>{
          'mac': 'aa:bb:cc:dd:ee:02',
          'ipv4': '192.168.1.20',
        },
        'aa:bb:cc:dd:ee:01': <String, Object?>{
          'mac': 'aa:bb:cc:dd:ee:01',
          'ipv4': '192.168.1.10',
        },
      });

      final hosts = (await h.repo.readHosts(const ReadBettercapHostsQuery()))
          .valueOrNull!;

      expect(hosts, hasLength(2));
    });

    for (final body in <Object?>[
      'texto',
      <String, Object?>{'uno': 1, 'dos': 'x'},
      <Object?>[],
    ]) {
      test('devuelve lista vacía para un cuerpo sin hosts', () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        await h.start();
        h.api.getResults['lan'] = BettercapApiOk(body);

        final hosts = (await h.repo.readHosts(const ReadBettercapHostsQuery()))
            .valueOrNull!;

        expect(hosts, isEmpty);
      });
    }

    test('recurre a session cuando lan falla', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiError(
        BettercapApiErrorKind.connection,
      );
      h.api.getResults['session'] = const BettercapApiOk(<Object?>[
        <String, Object?>{'mac': 'aa:bb:cc:dd:ee:01'},
      ]);

      final hosts = (await h.repo.readHosts(const ReadBettercapHostsQuery()))
          .valueOrNull!;

      expect(hosts.single.mac, 'aa:bb:cc:dd:ee:01');
      expect(h.api.getPaths, contains('session'));
    });

    test('normaliza un 401 de lan y session', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      const error = BettercapApiError(BettercapApiErrorKind.unauthorized);
      h.api.getResults['lan'] = error;
      h.api.getResults['session'] = error;

      final result = await h.repo.readHosts(const ReadBettercapHostsQuery());

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'unauthorized');
    });

    test('normaliza otro error de lan y session', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiError(
        BettercapApiErrorKind.badRequest,
        message: 'boom',
      );
      h.api.getResults['session'] = const BettercapApiError(
        BettercapApiErrorKind.server,
      );

      final result = await h.repo.readHosts(const ReadBettercapHostsQuery());

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'hosts_unavailable');
      expect((result.errorOrNull! as CouldNotExecute).details, 'server');
    });

    test('sin cuerpo en lan ni session usa el fallback', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiOk(null);
      h.api.getResults['session'] = const BettercapApiOk(null);

      final result = await h.repo.readHosts(const ReadBettercapHostsQuery());

      expect(result.errorOrNull!.code, 'hosts_unavailable');
    });

    test('respeta el tope de 512 hosts', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      final body = <Object?>[
        for (var index = 0; index < 600; index++)
          _host('m$index', ipv4: '10.0.${index ~/ 256}.${index % 256}'),
      ];
      h.api.getResults['lan'] = BettercapApiOk(body);

      final hosts = (await h.repo.readHosts(const ReadBettercapHostsQuery()))
          .valueOrNull!;

      expect(hosts, hasLength(512));
    });
  });

  group('readModules', () {
    test('sin motor devuelve engine_not_ready', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final result = await h.repo.readModules(
        const ReadBettercapModulesQuery(),
      );

      expect(result, isA<Failure<List<BettercapModuleState>>>());
      expect(result.errorOrNull!.code, 'engine_not_ready');
    });

    for (final error in <BettercapApiError>[
      const BettercapApiError(BettercapApiErrorKind.unauthorized),
      const BettercapApiError(
        BettercapApiErrorKind.server,
        message: 'modules boom',
      ),
    ]) {
      test('normaliza el error ${error.kind.name}', () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        await h.start();
        h.api.getResults['modules'] = error;

        final result = await h.repo.readModules(
          const ReadBettercapModulesQuery(),
        );

        expect(result.errorOrNull, isA<CouldNotExecute>());
        if (error.kind == BettercapApiErrorKind.unauthorized) {
          expect(result.errorOrNull!.code, 'unauthorized');
        } else {
          expect(result.errorOrNull!.code, 'modules_unavailable');
          expect(
            (result.errorOrNull! as CouldNotExecute).details,
            'modules boom',
          );
        }
      });
    }

    test('parsea una lista de módulos e ignora entradas inválidas', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['modules'] = const BettercapApiOk(<Object?>[
        <String, Object?>{'name': 'net.probe', 'running': true},
        <String, Object?>{'name': 'arp.spoof', 'running': 'si'},
        <String, Object?>{'name': 'dns.spoof', 'running': true},
        <String, Object?>{'name': '  '},
        <String, Object?>{'running': false},
        'no es un módulo',
      ]);

      final modules = (await h.repo.readModules(
        const ReadBettercapModulesQuery(),
      )).valueOrNull!;

      expect(modules.map((module) => module.name), <String>[
        'arp.spoof',
        'dns.spoof',
        'net.probe',
      ]);
      expect(modules.map((module) => module.running), <bool>[
        false,
        true,
        true,
      ]);
    });

    test('parsea el mapa modules con booleanos y mapas', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['modules'] = const BettercapApiOk(<String, Object?>{
        'modules': <String, Object?>{
          'net.probe': true,
          'arp.spoof': <String, Object?>{'running': true},
          'dns.spoof': <String, Object?>{'running': false},
        },
      });

      final modules = (await h.repo.readModules(
        const ReadBettercapModulesQuery(),
      )).valueOrNull!;

      expect(
        modules.map((module) => '${module.name}:${module.running}'),
        <String>['arp.spoof:true', 'dns.spoof:false', 'net.probe:true'],
      );
    });

    test(
      'parsea un mapa directo e ignora valores que no son mapa/bool',
      () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        await h.start();
        h.api.getResults['modules'] = const BettercapApiOk(<String, Object?>{
          'zeta': true,
          'alpha': <String, Object?>{'running': true},
          'beta': false,
          'gamma': 3,
        });

        final modules = (await h.repo.readModules(
          const ReadBettercapModulesQuery(),
        )).valueOrNull!;

        expect(
          modules.map((module) => '${module.name}:${module.running}'),
          <String>['alpha:true', 'beta:false', 'zeta:true'],
        );
      },
    );

    test('un cuerpo que no es lista ni mapa devuelve vacío', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['modules'] = const BettercapApiOk('nope');

      final modules = (await h.repo.readModules(
        const ReadBettercapModulesQuery(),
      )).valueOrNull!;

      expect(modules, isEmpty);
    });
  });

  group('runCommands', () {
    test('sin motor devuelve engine_not_ready', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final result = await h.repo.runCommands(
        const RunBettercapCommandsQuery(<String>['net.recon on']),
      );

      expect(result.errorOrNull!.code, 'engine_not_ready');
    });

    test('rechaza un comando que no pasa el saneado', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();

      final result = await h.repo.runCommands(
        const RunBettercapCommandsQuery(<String>['net.recon on; rm -rf /']),
      );

      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull!.code, 'command_rejected');
      expect(h.api.commands, isEmpty);
    });

    test('envía varios comandos saneados en orden', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();

      final result = await h.repo.runCommands(
        const RunBettercapCommandsQuery(<String>[
          '  net.recon on  ',
          'net.probe on',
        ]),
      );

      expect(result, isA<Success<void>>());
      expect(h.api.commands, <String>['net.recon on', 'net.probe on']);
    });

    test('una lista vacía no envía nada', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();

      final result = await h.repo.runCommands(
        const RunBettercapCommandsQuery(<String>[]),
      );

      expect(result, isA<Success<void>>());
      expect(h.api.commands, isEmpty);
    });

    test('detecta success:false en el cuerpo', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (_) =>
          const BettercapApiOk(<String, Object?>{'success': false});

      final result = await h.repo.runCommands(
        const RunBettercapCommandsQuery(<String>['arp.spoof on']),
      );

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'command_failed');
      expect((result.errorOrNull! as CouldNotExecute).details, 'arp.spoof on');
    });

    test('normaliza un 401', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (_) =>
          const BettercapApiError(BettercapApiErrorKind.unauthorized);

      final result = await h.repo.runCommands(
        const RunBettercapCommandsQuery(<String>['arp.spoof on']),
      );

      expect(result.errorOrNull!.code, 'unauthorized');
    });

    test('normaliza otro error de comando', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (_) => const BettercapApiError(
        BettercapApiErrorKind.server,
        message: 'boom',
      );

      final result = await h.repo.runCommands(
        const RunBettercapCommandsQuery(<String>['arp.spoof on']),
      );

      expect(result.errorOrNull!.code, 'command_failed');
      expect((result.errorOrNull! as CouldNotExecute).details, 'arp.spoof on');
    });
  });

  group('ensureDiscovery', () {
    test('sin motor devuelve engine_not_ready', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final result = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(),
      );

      expect(result.errorOrNull!.code, 'engine_not_ready');
    });

    test('aplica el throttle con reloj fijo', () async {
      var now = DateTime(2026, 10, 30, 12);
      final h = EngineRepoHarness(clock: () => now);
      addTearDown(h.dispose);
      await h.start();

      final first = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );
      now = now.add(const Duration(milliseconds: 500));
      final throttled = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );
      now = now.add(const Duration(milliseconds: 600));
      final allowed = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );

      expect(first, isA<Success<BettercapDiscoveryReport>>());
      expect(throttled.errorOrNull!.code, 'discovery_throttled');
      expect(allowed, isA<Success<BettercapDiscoveryReport>>());
    });

    test('falla si net.recon on no arranca', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (command) {
        if (command == 'net.recon on') {
          return const BettercapApiError(
            BettercapApiErrorKind.badRequest,
            message: 'recon boom',
          );
        }
        return const BettercapApiOk(<String, Object?>{'success': true});
      };

      final result = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );

      expect(result.errorOrNull!.code, 'discovery_failed');
      expect((result.errorOrNull! as CouldNotExecute).details, 'recon boom');
      expect(h.api.commands, isNot(contains('net.probe on')));
    });

    test('apaga probe si net.probe on falla', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (command) {
        if (command == 'net.probe on') {
          return const BettercapApiError(
            BettercapApiErrorKind.server,
            message: 'probe boom',
          );
        }
        return const BettercapApiOk(<String, Object?>{'success': true});
      };

      final result = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );

      expect(result.errorOrNull!.code, 'discovery_failed');
      expect(h.api.commands, contains('net.probe off'));
    });

    test('cancelDiscovery corta la espera y apaga probe', () async {
      final delay = ControlledDelay();
      final h = EngineRepoHarness(delay: delay.call);
      addTearDown(h.dispose);
      await h.start();

      final pending = h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 15),
      );
      await pumpEventQueue();
      h.repo.cancelDiscovery();
      final result = await pending;
      delay.release();

      expect(result.valueOrNull!.cancelled, isTrue);
      expect(h.api.commands, contains('net.probe off'));
    });

    test('con seconds 0 no espera', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiOk(<Object?>[
        <String, Object?>{'mac': 'aa:bb:cc:dd:ee:01'},
        <String, Object?>{'mac': 'aa:bb:cc:dd:ee:02'},
      ]);

      final result = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );

      expect(result.valueOrNull!.cancelled, isFalse);
      expect(result.valueOrNull!.found, 2);
    });

    test('configura las sondas antes de net.probe on', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();

      final result = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );

      expect(result, isA<Success<BettercapDiscoveryReport>>());
      expect(h.api.commands.take(6), <String>[
        'net.recon on',
        ...BettercapCommandBuilder.discoveryTuning(),
        'net.probe on',
      ]);
      expect(h.api.commands, contains('net.probe off'));
    });

    test(
      'ignora errores de las sondas opcionales y sigue descubriendo',
      () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        await h.start();
        h.api.postHandler = (command) {
          if (command.startsWith('set net.probe.')) {
            return const BettercapApiError(
              BettercapApiErrorKind.badRequest,
              message: 'unknown parameter',
            );
          }
          return const BettercapApiOk(<String, Object?>{'success': true});
        };
        h.api.getResults['lan'] = const BettercapApiOk(<Object?>[
          <String, Object?>{'mac': 'aa:bb:cc:dd:ee:01'},
        ]);

        final result = await h.repo.ensureDiscovery(
          const EnsureBettercapDiscoveryQuery(seconds: 0),
        );

        expect(result, isA<Success<BettercapDiscoveryReport>>());
        expect(result.valueOrNull!.found, 1);
        expect(
          h.api.commands.where(
            (command) => command.startsWith('set net.probe.'),
          ),
          BettercapCommandBuilder.discoveryTuning(),
        );
        expect(h.api.commands, contains('net.probe on'));
      },
    );

    test('falla si net.probe off no se apaga', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (command) {
        if (command == 'net.probe off') {
          return const BettercapApiError(
            BettercapApiErrorKind.server,
            message: 'off boom',
          );
        }
        return const BettercapApiOk(<String, Object?>{'success': true});
      };

      final result = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );

      expect(result.errorOrNull!.code, 'discovery_stop_failed');
      expect(
        (result.errorOrNull! as CouldNotExecute).details,
        contains('off boom'),
      );
    });

    test('si readHosts falla devuelve found 0', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.getResults['lan'] = const BettercapApiError(
        BettercapApiErrorKind.connection,
      );
      h.api.getResults['session'] = const BettercapApiError(
        BettercapApiErrorKind.server,
      );

      final result = await h.repo.ensureDiscovery(
        const EnsureBettercapDiscoveryQuery(seconds: 0),
      );

      expect(result.valueOrNull!.found, 0);
    });
  });

  group('planes', () {
    test('startPlan sin motor devuelve engine_not_ready', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final result = await h.repo.startPlan(
        StartBettercapPlanQuery(testPlan()),
      );

      expect(result, isA<Failure<BettercapExecution>>());
      expect(result.errorOrNull!.code, 'engine_not_ready');
    });

    test('stopPlan sin runner devuelve Success', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final result = await h.repo.stopPlan(
        const StopBettercapPlanQuery(reason: BettercapStopReason.timeout),
      );

      expect(result, isA<Success<BettercapStopReport>>());
      expect(result.valueOrNull!.reason, BettercapStopReason.timeout);
    });

    test('stopPlan timeout emite BettercapPlanAutoStopped', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);
      final plan = testPlan(techniques: const {BettercapTechnique.arpSpoof});
      await h.start();
      await h.repo.startPlan(StartBettercapPlanQuery(plan));

      final result = await h.repo.stopPlan(
        const StopBettercapPlanQuery(reason: BettercapStopReason.timeout),
      );

      expect(result.valueOrNull!.runId, plan.id);
      await pumpEventQueue();
      final notice = notices.whereType<BettercapPlanAutoStopped>().single;
      expect(notice.reason, BettercapStopReason.timeout);
    });

    test('stopPlan propaga los fallos sin emitir auto-stop', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);
      final plan = testPlan(techniques: const {BettercapTechnique.arpSpoof});
      await h.start();
      await h.repo.startPlan(StartBettercapPlanQuery(plan));
      h.api.postHandler = (command) {
        if (command == 'arp.spoof off') {
          return const BettercapApiError(
            BettercapApiErrorKind.badRequest,
            message: 'boom',
          );
        }
        return const BettercapApiOk(<String, Object?>{'success': true});
      };

      final result = await h.repo.stopPlan(
        const StopBettercapPlanQuery(reason: BettercapStopReason.manual),
      );

      expect(result.valueOrNull!.restored, isFalse);
      expect(result.valueOrNull!.failures, contains('arp.spoof off: boom'));
      await pumpEventQueue();
      expect(notices.whereType<BettercapPlanAutoStopped>(), isEmpty);
    });

    test('el temporizador del runner auto-detiene el plan', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);
      final plan = testPlan(techniques: const {BettercapTechnique.arpSpoof});
      await h.start();
      await h.repo.startPlan(StartBettercapPlanQuery(plan));

      h.timers.timers.single.fire();
      await pumpEventQueue(times: 20);

      expect(h.recorder.runs.single.reason, BettercapStopReason.timeout);
      expect(
        notices.whereType<BettercapPlanAutoStopped>().single.reason,
        BettercapStopReason.timeout,
      );
    });
  });
}
