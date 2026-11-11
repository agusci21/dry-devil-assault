import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/privilege_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/start_nmap_query.dart';

import '../nmap_test_helpers.dart';

void main() {
  group('NmapRepository.isRoot', () {
    test('returns true for uid 0', () async {
      final runner = FakeProcessRunner()
        ..runResult = const CommandResult(
          exitCode: 0,
          stdout: '0\n',
          stderr: '',
        );
      final repository = NmapRepository(processRunner: runner);

      final result = await repository.isRoot(const PrivilegeQuery());

      expect(result, isA<Success<bool>>());
      expect(result.valueOrNull, isTrue);
      expect(runner.lastExecutable, 'id');
      expect(runner.lastArguments, ['-u']);
    });

    test('returns false for a non-root uid', () async {
      final runner = FakeProcessRunner()
        ..runResult = const CommandResult(
          exitCode: 0,
          stdout: '1000\n',
          stderr: '',
        );
      final repository = NmapRepository(processRunner: runner);

      final result = await repository.isRoot(const PrivilegeQuery());

      expect(result.valueOrNull, isFalse);
    });

    test('maps a failed command to CouldNotExecute', () async {
      final runner = FakeProcessRunner()
        ..runResult = const CommandResult(
          exitCode: 1,
          stdout: '',
          stderr: 'id failed',
        );
      final repository = NmapRepository(processRunner: runner);

      final result = await repository.isRoot(const PrivilegeQuery());

      expect(result, isA<Failure<bool>>());
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error!.code, 'nmap_privilege_check_failed');
      expect(error.message, contains('id failed'));
    });

    test('maps an exception to CouldNotExecute', () async {
      final runner = FakeProcessRunner()..runError = StateError('boom');
      final repository = NmapRepository(processRunner: runner);

      final result = await repository.isRoot(const PrivilegeQuery());

      expect(result, isA<Failure<bool>>());
      expect(result.errorOrNull!.code, 'nmap_privilege_check_failed');
      expect(result.errorOrNull!.message, contains('boom'));
    });

    test('uses the fallback detail when stderr is empty', () async {
      final runner = FakeProcessRunner()
        ..runResult = const CommandResult(exitCode: 1, stdout: '', stderr: '');
      final repository = NmapRepository(processRunner: runner);

      final result = await repository.isRoot(const PrivilegeQuery());

      expect(result.errorOrNull!.message, contains('No se pudo comprobar'));
    });
  });

  group('NmapRepository.start', () {
    test('maps the process handle to a session', () async {
      final handle = FakeProcessHandle();
      final runner = FakeProcessRunner()..startHandle = handle;
      final output = FakeNmapXmlOutput(contents: '<nmaprun/>');
      final factory = FakeNmapXmlOutputFactory()..output = output;
      final repository = NmapRepository(
        processRunner: runner,
        xmlOutputFactory: factory,
      );
      final command = fakeCommand();

      final result = await repository.start(StartNmapQuery(command));

      expect(result, isA<Success<NmapSession>>());
      final session = result.valueOrNull!;
      expect(runner.lastExecutable, 'sudo');
      expect(runner.lastArguments, [...command.arguments, '-oX', output.path]);
      expect(factory.createCalls, 1);

      final stdout = session.stdoutLines.first;
      final stderr = session.stderrLines.first;
      handle.emitStdout('one');
      handle.emitStderr('two');
      expect(await stdout, 'one');
      expect(await stderr, 'two');
      session.stop();
      expect(handle.killCalls, 1);
      await handle.finish(0);
      expect(await session.exitCode, 0);
      expect(await session.reportXml, '<nmaprun/>');
      expect(output.readCalls, 1);
    });

    test('maps a start exception to CouldNotExecute and cleans up', () async {
      final runner = FakeProcessRunner()..startError = StateError('no nmap');
      final output = FakeNmapXmlOutput(contents: '<nmaprun/>');
      final factory = FakeNmapXmlOutputFactory()..output = output;
      final repository = NmapRepository(
        processRunner: runner,
        xmlOutputFactory: factory,
      );

      final result = await repository.start(StartNmapQuery(fakeCommand()));

      expect(result, isA<Failure<NmapSession>>());
      expect(result.errorOrNull!.code, 'nmap_start_failed');
      expect(result.errorOrNull!.message, contains('no nmap'));
      expect(output.readCalls, 1);
    });

    test('maps a factory failure to CouldNotExecute', () async {
      final factory = FakeNmapXmlOutputFactory()
        ..createError = StateError('no temp dir');
      final repository = NmapRepository(
        processRunner: FakeProcessRunner(),
        xmlOutputFactory: factory,
      );

      final result = await repository.start(StartNmapQuery(fakeCommand()));

      expect(result, isA<Failure<NmapSession>>());
      expect(result.errorOrNull!.code, 'nmap_start_failed');
      expect(result.errorOrNull!.message, contains('no temp dir'));
    });

    test('report reading failures become a null report', () async {
      final handle = FakeProcessHandle();
      final runner = FakeProcessRunner()..startHandle = handle;
      final output = FakeNmapXmlOutput()..readError = StateError('read failed');
      final repository = NmapRepository(
        processRunner: runner,
        xmlOutputFactory: FakeNmapXmlOutputFactory()..output = output,
      );

      final result = await repository.start(StartNmapQuery(fakeCommand()));
      await handle.finish(0);

      expect(await result.valueOrNull!.reportXml, isNull);
    });

    test('expone interrupt cableado al handle del proceso', () async {
      final handle = FakeProcessHandle();
      final runner = FakeProcessRunner()..startHandle = handle;
      final repository = NmapRepository(
        processRunner: runner,
        xmlOutputFactory: FakeNmapXmlOutputFactory(),
      );

      final result = await repository.start(StartNmapQuery(fakeCommand()));
      final session = result.valueOrNull!;

      session.interrupt();
      expect(handle.interruptCalls, 1);

      await handle.finish(0);
      expect(await session.exitCode, 0);
    });
  });
}
