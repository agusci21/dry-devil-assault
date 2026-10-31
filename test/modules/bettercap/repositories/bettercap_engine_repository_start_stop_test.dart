import 'dart:async';
import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/integrations/bettercap/i_port_allocator.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_plan_runner.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_engine_query.dart';
import 'package:flutter_test/flutter_test.dart';

import '../entities/bettercap_fixtures.dart';
import 'bettercap_engine_repository_test_helpers.dart';
import 'bettercap_engine_test_fakes.dart';

/// Runner que siempre falla al detener el plan.
final class _FailingPlanRunner implements IBettercapPlanRunner {
  _FailingPlanRunner(this.plan);

  final BettercapPlan plan;

  @override
  BettercapPlan? get activePlan => plan;

  @override
  BettercapExecution? get activeExecution => null;

  @override
  Future<Result<BettercapExecution>> start(BettercapPlan plan) async {
    return Success(
      BettercapExecution(plan: plan, startedAt: DateTime(2026, 10, 30, 12)),
    );
  }

  @override
  Future<Result<BettercapStopReport>> stop(BettercapStopReason reason) async {
    return const Failure<BettercapStopReport>(
      CouldNotExecute('plan_stop_failed'),
    );
  }

  @override
  void addEvent(BettercapEvent event) {}
}

/// Reserva de puerto que siempre falla.
final class _ThrowingPortAllocator implements IPortAllocator {
  @override
  Future<int> allocate() async => throw StateError('port boom');
}

void main() {
  group('start exitoso', () {
    test('arranca el motor con los argumentos, credenciales y canal', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final result = await h.start();

      expect(result, isA<Success<BettercapEngine>>());
      final engine = result.valueOrNull!;
      expect(h.repo.engine, same(engine));
      expect(engine.interfaceName, 'eth0');
      expect(engine.ipv4, '192.168.1.10');
      expect(engine.prefix, '24');
      expect(engine.cidr, '192.168.1.10/24');
      expect(engine.mac, 'b8:27:eb:12:34:56');
      expect(engine.gatewayIpv4, '192.168.1.1');
      expect(engine.gatewayMac, 'aa:bb:cc:dd:ee:ff');
      expect(engine.version, '2.32.0');
      expect(engine.startedAt, DateTime(2026, 10, 30, 12));
      expect(
        engine.sessionId,
        DateTime(2026, 10, 30, 12).microsecondsSinceEpoch.toString(),
      );

      expect(h.process.lastStartExecutable, 'bettercap');
      expect(h.process.lastStartArguments, <String>[
        '-no-colors',
        '-no-history',
        '-iface',
        'eth0',
        '-caplet',
        h.caplet.path,
      ]);

      final username = h.apiFactory.lastUsername!;
      final password = h.apiFactory.lastPassword!;
      expect(h.apiFactory.lastPort, 18080);
      expect(h.caplet.content, contains('set api.rest.port 18080'));
      expect(h.caplet.content, contains('set api.rest.username $username'));
      expect(h.caplet.content, contains('set api.rest.password $password'));
      expect(h.caplet.deleteCalls, 1);
      expect(h.shutdown.callbacks, hasLength(1));

      final channel = h.channels.last;
      expect(channel.connectCalls, 1);
      expect(
        channel.lastUri.toString(),
        'ws://127.0.0.1:18080/api/events?n=100',
      );
      expect(
        channel.lastHeaders['Authorization'],
        'Basic ${base64Encode(utf8.encode('$username:$password'))}',
      );
      expect(
        h.api.getPaths,
        containsAll(<String>['started-at', 'interface', 'gateway']),
      );
    });

    test('un segundo start devuelve el mismo motor sin reiniciar', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      await h.start();
      final first = h.repo.engine;
      final second = await h.start();

      expect(second, isA<Success<BettercapEngine>>());
      expect(second.valueOrNull, same(first));
      expect(h.process.startCalls, 1);
      expect(h.apiFactory.createCalls, 1);
      expect(h.channels.channels, hasLength(1));
    });

    test('un start concurrente devuelve engine_starting', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final gate = Completer<void>();
      h.process.runHandler = (executable, arguments) {
        if (executable != 'which') return null;
        return gate.future.then(
          (_) => const CommandResult(
            exitCode: 0,
            stdout: '/usr/bin/bettercap',
            stderr: '',
          ),
        );
      };

      final first = h.start();
      final second = await h.start();

      expect(second.errorOrNull, isA<InvalidOperation>());
      expect(second.errorOrNull!.code, 'engine_starting');

      gate.complete();
      expect(await first, isA<Success<BettercapEngine>>());
    });

    test('procesa stdout/stderr y frames del canal de eventos', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final events = <BettercapEvent>[];
      final notices = <BettercapEngineNotice>[];
      final eventSub = h.repo.events.listen(events.add);
      final noticeSub = h.repo.notices.listen(notices.add);
      addTearDown(eventSub.cancel);
      addTearDown(noticeSub.cancel);

      await h.start();
      for (var index = 0; index < 60; index++) {
        h.handle.emitStdout('out $index');
        h.handle.emitStderr('err $index');
      }
      const frame = '{"tag":"x","time":"2026-10-30T12:00:00Z"}';
      h.channels.last.emit(frame);
      h.channels.last.emit(frame);
      await pumpEventQueue();

      expect(events, hasLength(1));
      expect(events.single.tag, 'x');
      expect(events.single.seq, 0);
      expect(notices.whereType<BettercapEventsConnected>(), hasLength(1));
    });
  });

  group('preflight', () {
    test('which lanza una excepción', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.process.runError = StateError('which boom');

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'bettercap_unavailable');
      expect(
        (result.errorOrNull! as CouldNotExecute).details,
        contains('which boom'),
      );
      expect(h.process.startCalls, 0);
      expect(h.caplet.content, isNull);
    });

    test('which devuelve exit 1', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.process.setResult('which', const [
        'bettercap',
      ], const CommandResult(exitCode: 1, stdout: '', stderr: ''));

      final result = await h.start();

      expect(result.errorOrNull, isA<NotFound>());
      expect(result.errorOrNull!.code, 'bettercap_unavailable');
    });

    test('which devuelve otro exit distinto de 0/1', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.process.setResult('which', const [
        'bettercap',
      ], const CommandResult(exitCode: 2, stdout: '', stderr: 'which failed'));

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'bettercap_unavailable');
      expect((result.errorOrNull! as CouldNotExecute).details, 'which failed');
    });

    for (final version in <String>['not a version', 'bettercap 2.29.0']) {
      test('rechaza la versión "$version"', () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        h.process.setResult('bettercap', const [
          '-version',
        ], CommandResult(exitCode: 0, stdout: version, stderr: ''));

        final result = await h.start();

        expect(result.errorOrNull, isA<InvalidOperation>());
        expect(result.errorOrNull!.code, 'bettercap_version_unsupported');
        expect(h.process.startCalls, 0);
      });
    }

    for (final uid in <CommandResult>[
      const CommandResult(exitCode: 1, stdout: '0', stderr: ''),
      const CommandResult(exitCode: 0, stdout: '1000', stderr: ''),
    ]) {
      test(
        'exige root (exit ${uid.exitCode}, stdout "${uid.stdout}")',
        () async {
          final h = EngineRepoHarness();
          addTearDown(h.dispose);
          h.process.setResult('id', const ['-u'], uid);

          final result = await h.start();

          expect(result.errorOrNull, isA<InvalidOperation>());
          expect(result.errorOrNull!.code, 'root_required');
        },
      );
    }

    test('detecta un huérfano que sigue vivo tras pkill', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      var pgrepCalls = 0;
      h.process.runHandler = (executable, arguments) {
        if (executable != 'pgrep') return null;
        pgrepCalls++;
        return const CommandResult(exitCode: 0, stdout: '123', stderr: '');
      };

      final result = await h.start();

      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull!.code, 'engine_orphan');
      expect(pgrepCalls, 2);
      expect(h.process.runExecutables, contains('pkill'));
    });

    test('continúa si el huérfano desaparece tras pkill', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      var pgrepCalls = 0;
      h.process.runHandler = (executable, arguments) {
        if (executable != 'pgrep') return null;
        pgrepCalls++;
        return CommandResult(
          exitCode: pgrepCalls == 1 ? 0 : 1,
          stdout: '',
          stderr: '',
        );
      };

      final result = await h.start();

      expect(result, isA<Success<BettercapEngine>>());
      expect(pgrepCalls, 2);
      expect(h.process.runExecutables, contains('pkill'));
    });

    test('falla si pgrep devuelve un error inesperado', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.process.setResult('pgrep', const [
        '-x',
        'bettercap',
      ], const CommandResult(exitCode: 2, stdout: '', stderr: 'pgrep down'));

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'engine_orphan_check_failed');
      expect((result.errorOrNull! as CouldNotExecute).details, 'pgrep down');
    });

    test('propaga el fallo al listar interfaces', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.interfaces.result = const Failure<List<BettercapInterface>>(
        GenericError(),
      );

      final result = await h.start();

      expect(result.errorOrNull, isA<GenericError>());
      expect(result.errorOrNull!.code, 'unexpected_error');
    });

    test('rechaza una lista de interfaces vacía', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.interfaces.result = const Success<List<BettercapInterface>>(
        <BettercapInterface>[],
      );

      final result = await h.start();

      expect(result.errorOrNull, isA<NotFound>());
      expect(result.errorOrNull!.code, 'invalid_interface');
    });

    test('rechaza una interfaz que no está en la lista', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.interfaces.result = Success<List<BettercapInterface>>(
        <BettercapInterface>[testInterface(name: 'wlan0')],
      );

      final result = await h.start('eth0');

      expect(result.errorOrNull, isA<NotFound>());
      expect(result.errorOrNull!.code, 'invalid_interface');
      expect(h.process.startCalls, 0);
    });
  });

  group('fallos de arranque', () {
    test('normaliza el fallo del asignador de puerto', () async {
      final h = EngineRepoHarness(portAllocator: _ThrowingPortAllocator());
      addTearDown(h.dispose);

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'engine_start_failed');
      expect(
        (result.errorOrNull! as CouldNotExecute).details,
        contains('port boom'),
      );
      expect(h.process.startCalls, 0);
      expect(h.caplet.content, isNull);
    });

    test('normaliza el fallo al escribir el caplet', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.caplet.writeError = StateError('caplet boom');

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'engine_start_failed');
      expect(
        (result.errorOrNull! as CouldNotExecute).details,
        contains('caplet boom'),
      );
      expect(h.process.startCalls, 0);
      expect(h.caplet.content, isNull);
    });

    test('normaliza el fallo al lanzar el proceso', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.process.startError = StateError('start boom');

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'engine_start_failed');
      expect(h.apiFactory.createCalls, 0);
      expect(h.caplet.deleteCalls, 1);
    });

    test('libera el handle si la factory de API lanza', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.apiFactory.createError = StateError('factory boom');

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'engine_start_failed');
      expect(h.handle.interruptCalls, 1);
      expect(h.api.closed, isFalse);
      expect(h.caplet.deleteCalls, 1);
    });

    test('libera el handle si la API lanza tras readiness', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.api.getHandler = (path) {
        if (path == 'interface') throw StateError('get boom');
        return null;
      };

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'engine_start_failed');
      expect(h.handle.interruptCalls, 1);
      expect(h.api.closed, isTrue);
      expect(h.caplet.deleteCalls, 1);
    });
  });

  group('readiness', () {
    test('reintenta tras 401 y errores hasta recibir ok', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      var calls = 0;
      h.api.getHandler = (path) {
        if (path == 'started-at') {
          calls++;
          if (calls == 1) {
            return const BettercapApiError(BettercapApiErrorKind.unauthorized);
          }
          if (calls == 2) {
            return const BettercapApiError(BettercapApiErrorKind.connection);
          }
          return const BettercapApiOk(null);
        }
        if (path == '') {
          return const BettercapApiError(BettercapApiErrorKind.connection);
        }
        return null;
      };

      final result = await h.start();

      expect(result, isA<Success<BettercapEngine>>());
      expect(calls, 3);
      expect(h.api.getPaths.where((path) => path == '').length, 2);
    });

    test('usa /api/session cuando started-at no existe', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.api.getHandler = (path) {
        if (path == 'started-at') {
          return const BettercapApiError(
            BettercapApiErrorKind.badRequest,
            status: 404,
            message: 'not found',
          );
        }
        if (path == '') {
          return const BettercapApiOk(<String, Object?>{
            'started-at': '2026-10-30T12:00:00Z',
          });
        }
        return null;
      };

      final result = await h.start();

      expect(result, isA<Success<BettercapEngine>>());
      expect(h.api.getPaths, contains(''));
    });

    test('expira con engine_start_timeout y libera recursos', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.api.getResults['started-at'] = const BettercapApiError(
        BettercapApiErrorKind.connection,
      );
      h.api.getResults[''] = const BettercapApiError(
        BettercapApiErrorKind.connection,
      );

      final result = await h.start();

      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.code, 'engine_start_timeout');
      final attempts = h.api.getPaths
          .where((path) => path == 'started-at')
          .length;
      expect(attempts, 5);
      expect(h.handle.interruptCalls, 1);
      expect(h.api.closed, isTrue);
      expect(h.caplet.deleteCalls, 1);
    });

    test('incluye la cola de stdout en el detalle del timeout', () async {
      late EngineRepoHarness h;
      var emitted = false;
      h = EngineRepoHarness(
        readinessTimeout: const Duration(milliseconds: 40),
        readinessInterval: const Duration(milliseconds: 10),
        delay: (duration) async {
          if (emitted) return;
          emitted = true;
          for (var index = 0; index < 6; index++) {
            h.handle.emitStdout('stdout line $index');
          }
        },
      );
      addTearDown(h.dispose);
      h.api.getResults['started-at'] = const BettercapApiError(
        BettercapApiErrorKind.connection,
      );
      h.api.getResults[''] = const BettercapApiError(
        BettercapApiErrorKind.connection,
      );

      final result = await h.start();

      final details = (result.errorOrNull! as CouldNotExecute).details!;
      expect(details, contains('stdout:'));
      expect(details, contains('stdout line 5'));
      expect(details, isNot(contains('stdout line 0')));
    });

    test('con timeout cero hace un solo intento', () async {
      final h = EngineRepoHarness(readinessTimeout: Duration.zero);
      addTearDown(h.dispose);
      h.api.getResults['started-at'] = const BettercapApiError(
        BettercapApiErrorKind.timeout,
      );
      h.api.getResults[''] = const BettercapApiError(
        BettercapApiErrorKind.timeout,
      );

      final result = await h.start();

      expect(result.errorOrNull!.code, 'engine_start_timeout');
      expect(h.api.getPaths.where((path) => path == 'started-at').length, 1);
    });

    test('acepta un intervalo menor a un milisegundo', () async {
      final h = EngineRepoHarness(readinessInterval: Duration.zero);
      addTearDown(h.dispose);

      final result = await h.start();

      expect(result, isA<Success<BettercapEngine>>());
    });
  });

  group('interface y gateway', () {
    test('usa los datos de la interfaz si la API devuelve no-map', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.api.getResults['interface'] = const BettercapApiOk('nope');
      h.api.getResults['gateway'] = const BettercapApiOk(<Object?>[1, 2]);

      final engine = (await h.start()).valueOrNull!;

      expect(engine.interfaceName, 'eth0');
      expect(engine.ipv4, '192.168.1.10');
      expect(engine.prefix, '24');
      expect(engine.mac, 'b8:27:eb:12:34:56');
      expect(engine.gatewayIpv4, isNull);
      expect(engine.gatewayMac, isNull);
    });

    test('parsea prefix CIDR y gateway con campo ip', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.api.getResults['interface'] = const BettercapApiOk(<String, Object?>{
        'name': null,
        'ipv4': '10.0.0.5/16',
        'mac': '',
        'prefix': null,
        'netmask': null,
      });
      h.api.getResults['gateway'] = const BettercapApiOk(<String, Object?>{
        'ip': '172.16.0.1',
      });

      final engine = (await h.start()).valueOrNull!;

      expect(engine.interfaceName, 'eth0');
      expect(engine.ipv4, '10.0.0.5');
      expect(engine.prefix, '16');
      expect(engine.mac, 'b8:27:eb:12:34:56');
      expect(engine.gatewayIpv4, '172.16.0.1');
      expect(engine.gatewayMac, isNull);
    });

    test('acepta prefix numérico', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.api.getResults['interface'] = const BettercapApiOk(<String, Object?>{
        'prefix': 20,
      });

      final engine = (await h.start()).valueOrNull!;

      expect(engine.prefix, '20');
    });

    test('convierte netmask válida a prefijo', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      h.api.getResults['interface'] = const BettercapApiOk(<String, Object?>{
        'netmask': '255.255.255.0',
      });

      final engine = (await h.start()).valueOrNull!;

      expect(engine.prefix, '24');
    });

    for (final netmask in <String>['255.255.0', '255.255.x.0']) {
      test('ignora la netmask inválida "$netmask"', () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        h.api.getResults['interface'] = BettercapApiOk(<String, Object?>{
          'netmask': netmask,
        });

        final engine = (await h.start()).valueOrNull!;

        expect(engine.prefix, '24');
      });
    }
  });

  group('stop', () {
    test('sin motor devuelve Success y reutiliza el último reporte', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);

      final first = await h.stop(BettercapStopReason.timeout);

      expect(first, isA<Success<BettercapStopReport>>());
      expect(first.valueOrNull!.reason, BettercapStopReason.timeout);
      expect(first.valueOrNull!.restored, isTrue);

      await h.start();
      await h.stop(BettercapStopReason.manual);
      final last = await h.stop(BettercapStopReason.engineLost);

      expect(last.valueOrNull!.reason, BettercapStopReason.manual);
    });

    test('apaga los siete módulos, interrumpe y libera recursos', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);

      await h.start();
      final result = await h.stop();

      final report = result.valueOrNull!;
      expect(report.reason, BettercapStopReason.manual);
      expect(report.restored, isTrue);
      expect(report.failures, isEmpty);
      expect(h.api.commands, engineStopCommands);
      expect(h.handle.interruptCalls, 1);
      expect(h.api.closed, isTrue);
      expect(h.repo.engine, isNull);
      expect(h.shutdown.callbacks, isEmpty);
      await pumpEventQueue();
      expect(notices.whereType<BettercapProcessExited>().single.code, 0);
    });

    test('el callback de apagado detiene el motor con appExit', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();

      await h.shutdown.run();

      expect(h.repo.engine, isNull);
      expect(h.api.closed, isTrue);
      expect(h.shutdown.callbacks, isEmpty);
    });

    test('marca restored false cuando fallan comandos off', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (_) => const BettercapApiError(
        BettercapApiErrorKind.badRequest,
        status: 400,
        message: 'boom',
      );

      final report = (await h.stop()).valueOrNull!;

      expect(report.restored, isFalse);
      expect(report.failures, hasLength(engineStopCommands.length));
      expect(report.failures.first, 'https.proxy off: boom');
    });

    test('ignora comandos ya parados o ya iniciados', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();
      h.api.postHandler = (command) {
        return switch (command) {
          'https.proxy off' => const BettercapApiOk(<String, Object?>{
            'success': false,
            'msg': 'not running',
          }),
          'http.proxy off' => const BettercapApiError(
            BettercapApiErrorKind.badRequest,
            message: 'already running',
          ),
          'dns.spoof off' => const BettercapApiError(
            BettercapApiErrorKind.unauthorized,
          ),
          'net.sniff off' => const BettercapApiOk(<String, Object?>{
            'success': false,
          }),
          'arp.spoof off' => const BettercapApiError(
            BettercapApiErrorKind.server,
          ),
          _ => const BettercapApiOk(<String, Object?>{'success': true}),
        };
      };

      final report = (await h.stop()).valueOrNull!;

      expect(report.restored, isFalse);
      expect(report.failures, <String>[
        'dns.spoof off: unauthorized',
        'net.sniff off: command_failed',
        'arp.spoof off: server',
      ]);
    });

    test('mata el proceso si no sale tras interrupt', () async {
      final h = EngineRepoHarness(
        handle: FakeProcessHandle(autoExitOnInterrupt: false),
      );
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);

      await h.start();
      final result = await h.stop();

      expect(result.valueOrNull!.restored, isTrue);
      expect(h.handle.killCalls, 1);
      await pumpEventQueue();
      expect(notices.whereType<BettercapProcessExited>().single.code, -9);
    });

    test('devuelve -1 si el proceso tampoco sale tras kill', () async {
      final h = EngineRepoHarness(
        handle: FakeProcessHandle(
          autoExitOnInterrupt: false,
          autoExitOnKill: false,
        ),
      );
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);

      await h.start();
      final result = await h.stop();

      expect(result.valueOrNull!.restored, isTrue);
      expect(h.handle.killCalls, 1);
      await pumpEventQueue();
      expect(notices.whereType<BettercapProcessExited>().single.code, -1);
    });

    test(
      'una segunda parada concurrente usa el último reporte o default',
      () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        await h.start();

        final gate = Completer<void>();
        h.api.postHandler = (command) async {
          await gate.future;
          return const BettercapApiOk(<String, Object?>{'success': true});
        };
        final first = h.repo.stop(
          const StopBettercapEngineQuery(reason: BettercapStopReason.manual),
        );
        await Future<void>.delayed(Duration.zero);
        final second = await h.repo.stop(
          const StopBettercapEngineQuery(
            reason: BettercapStopReason.engineLost,
          ),
        );

        expect(second.valueOrNull!.reason, BettercapStopReason.engineLost);
        expect(second.valueOrNull!.restored, isTrue);

        gate.complete();
        expect((await first).valueOrNull!.reason, BettercapStopReason.manual);

        // El handle anterior ya terminó; el segundo arranque usa uno nuevo.
        h.process.startHandle = FakeProcessHandle();
        await h.start();
        final gate2 = Completer<void>();
        h.api.postHandler = (command) async {
          await gate2.future;
          return const BettercapApiOk(<String, Object?>{'success': true});
        };
        final third = h.repo.stop(
          const StopBettercapEngineQuery(reason: BettercapStopReason.timeout),
        );
        await Future<void>.delayed(Duration.zero);
        final fourth = await h.repo.stop(
          const StopBettercapEngineQuery(
            reason: BettercapStopReason.engineLost,
          ),
        );

        expect(fourth.valueOrNull!.reason, BettercapStopReason.manual);

        gate2.complete();
        await third;
      },
    );

    test('para el plan activo y propaga su runId', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final plan = testPlan(techniques: const {BettercapTechnique.arpSpoof});
      await h.start();
      final started = await h.repo.startPlan(StartBettercapPlanQuery(plan));
      expect(started.isSuccess, isTrue);

      final report = (await h.stop(BettercapStopReason.manual)).valueOrNull!;

      expect(report.runId, plan.id);
      expect(report.restored, isTrue);
      expect(h.recorder.runs, hasLength(1));
      expect(h.recorder.runs.single.id, plan.id);
      expect(h.recorder.runs.single.reason, BettercapStopReason.manual);
    });

    test('propaga los fallos del plan al reporte final', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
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

      final report = (await h.stop()).valueOrNull!;

      expect(report.restored, isFalse);
      expect(report.runId, plan.id);
      expect(report.failures, contains('arp.spoof off: boom'));
      expect(h.recorder.runs.single.result, BettercapRunResult.failed);
    });

    test(
      'detecta la salida espontánea del proceso y libera recursos',
      () async {
        final h = EngineRepoHarness();
        addTearDown(h.dispose);
        final notices = <BettercapEngineNotice>[];
        final sub = h.repo.notices.listen(notices.add);
        addTearDown(sub.cancel);
        await h.start();

        h.handle.finish(7);
        await pumpEventQueue();

        expect(notices.whereType<BettercapProcessExited>().single.code, 7);
        expect(h.repo.engine, isNull);
        expect(h.api.closed, isTrue);
        expect(h.shutdown.callbacks, isEmpty);
      },
    );

    test('para el plan activo si el motor se pierde', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final plan = testPlan(techniques: const {BettercapTechnique.arpSpoof});
      await h.start();
      await h.repo.startPlan(StartBettercapPlanQuery(plan));

      h.handle.finish(1);
      await pumpEventQueue(times: 20);

      expect(h.recorder.runs, hasLength(1));
      expect(h.recorder.runs.single.reason, BettercapStopReason.engineLost);
      expect(h.repo.engine, isNull);
    });

    test('normaliza una excepción durante la parada del plan', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final plan = testPlan(techniques: const {BettercapTechnique.arpSpoof});
      await h.start();
      await h.repo.startPlan(StartBettercapPlanQuery(plan));
      h.api.postHandler = (_) => throw StateError('stop boom');

      final report = (await h.stop()).valueOrNull!;

      expect(report.restored, isFalse);
      expect(report.runId, isNull);
      expect(report.failures.single, startsWith('unexpected:'));
      expect(h.recorder.runs, isEmpty);
      expect(h.api.closed, isTrue);
      expect(h.repo.engine, isNull);
    });
  });

  test('stop registra el fallo del runner del plan', () async {
    final plan = testPlan();
    final h = EngineRepoHarness(
      planRunnerFactory: (_) => _FailingPlanRunner(plan),
    );
    addTearDown(h.dispose);
    await h.start();
    await h.repo.startPlan(StartBettercapPlanQuery(plan));

    final report = (await h.stop()).valueOrNull!;

    expect(report.restored, isFalse);
    expect(report.failures, contains('plan_stop_failed'));
  });

  group('dispose', () {
    test('detiene el motor y cierra los controllers', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();

      await h.repo.dispose();

      expect(h.repo.engine, isNull);
      expect(h.api.closed, isTrue);
      expect(await h.repo.events.toList(), isEmpty);
      expect(await h.repo.notices.toList(), isEmpty);
    });

    test('es idempotente', () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      await h.start();

      await h.repo.dispose();
      await h.repo.dispose();

      expect(h.repo.engine, isNull);
    });
  });
}
