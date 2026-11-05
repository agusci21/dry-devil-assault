import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/field_control_repository.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/read_field_status_query.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/run_field_action_query.dart';

final class _Call {
  const _Call(this.executable, this.arguments);

  final String executable;
  final List<String> arguments;
}

final class _FakeProcessRunner implements IProcessRunner {
  _FakeProcessRunner({this.result, this.error});

  CommandResult? result;
  Object? error;
  final List<_Call> calls = <_Call>[];

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls.add(_Call(executable, List<String>.from(arguments)));
    if (error != null) {
      throw error!;
    }
    return result ?? const CommandResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) =>
      throw UnimplementedError();
}

CommandResult _result({
  required int exitCode,
  String stdout = '',
  String stderr = '',
}) => CommandResult(exitCode: exitCode, stdout: stdout, stderr: stderr);

void main() {
  group('FieldControlRepository.readStatus', () {
    test('returns a synthetic state for scripts without status', () async {
      final runner = _FakeProcessRunner();
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.poweroff),
      );

      expect(result.isSuccess, isTrue);
      final status = result.valueOrNull!;
      expect(status.service, FieldService.poweroff);
      expect(status.installed, isTrue);
      expect(status.enabled, isTrue);
      expect(status.active, isFalse);
      expect(status.detail, 'sin estado');
      expect(status.remainingSeconds, 0);
      expect(runner.calls, isEmpty);
    });

    test('parses installed/enabled/active and remaining seconds', () async {
      final runner = _FakeProcessRunner(
        result: _result(
          exitCode: 0,
          stdout:
              '{"installed":true,"enabled":true,"active":true,'
              '"detail":"ok","remaining":42}',
        ),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.pairing),
      );

      expect(result.isSuccess, isTrue);
      final status = result.valueOrNull!;
      expect(status.service, FieldService.pairing);
      expect(status.installed, isTrue);
      expect(status.enabled, isTrue);
      expect(status.active, isTrue);
      expect(status.detail, 'ok');
      expect(status.remainingSeconds, 42);
      expect(
        runner.calls.single.executable,
        '/usr/local/sbin/dry-devil-pairing',
      );
      expect(runner.calls.single.arguments, <String>['status', '--json']);
    });

    test(
      'tolerates non-bool fields and remainingSeconds as a double',
      () async {
        final runner = _FakeProcessRunner(
          result: _result(
            exitCode: 0,
            stdout:
                '{"installed":"yes","enabled":1,"active":null,'
                '"detail":5,"remainingSeconds":7.9}',
          ),
        );
        final repository = FieldControlRepository(processRunner: runner);

        final result = await repository.readStatus(
          const ReadFieldStatusQuery(FieldService.kiosk),
        );

        final status = result.valueOrNull!;
        expect(status.installed, isFalse);
        expect(status.enabled, isFalse);
        expect(status.active, isFalse);
        expect(status.detail, isEmpty);
        expect(status.remainingSeconds, 7);
      },
    );

    test('defaults remainingSeconds to zero when absent', () async {
      final runner = _FakeProcessRunner(
        result: _result(
          exitCode: 3,
          stdout:
              '{"installed":false,"enabled":true,"active":false,'
              '"detail":"faltan dependencias"}',
        ),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.bluetooth),
      );

      expect(result.isSuccess, isTrue);
      final status = result.valueOrNull!;
      expect(status.installed, isFalse);
      expect(status.enabled, isTrue);
      expect(status.active, isFalse);
      expect(status.detail, 'faltan dependencias');
      expect(status.remainingSeconds, 0);
    });

    test(
      'forces installed=false on exit 3 even if JSON says otherwise',
      () async {
        final runner = _FakeProcessRunner(
          result: _result(
            exitCode: 3,
            stdout: '{"installed":true,"enabled":false,"active":false}',
          ),
        );
        final repository = FieldControlRepository(processRunner: runner);

        final result = await repository.readStatus(
          const ReadFieldStatusQuery(FieldService.display),
        );

        expect(result.valueOrNull!.installed, isFalse);
      },
    );

    test('fails on invalid JSON with stderr details', () async {
      final runner = _FakeProcessRunner(
        result: _result(
          exitCode: 0,
          stdout: 'not json',
          stderr: 'parse error\n',
        ),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.terminal),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, 'field_status_failed');
      expect(error.details, 'parse error');
    });

    test('fails on empty output and falls back to the exit code', () async {
      final runner = _FakeProcessRunner(
        result: _result(exitCode: 0, stdout: '   '),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.control),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.details, 'exit_code=0');
    });

    test('fails when the JSON is not an object', () async {
      final runner = _FakeProcessRunner(
        result: _result(exitCode: 0, stdout: '[]'),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.control),
      );

      expect(result.isFailure, isTrue);
    });

    test('fails on an unexpected exit code', () async {
      final runner = _FakeProcessRunner(
        result: _result(exitCode: 1, stdout: '{}', stderr: 'boom'),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.terminal),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, 'field_status_failed');
      expect(error.details, 'boom');
    });

    test('treats exit 127 as not installed', () async {
      final runner = _FakeProcessRunner(
        result: _result(exitCode: 127, stderr: 'not found'),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.kiosk),
      );

      expect(result.isSuccess, isTrue);
      final status = result.valueOrNull!;
      expect(status.installed, isFalse);
      expect(status.detail, 'no instalado');
    });

    test('treats a missing executable as not installed', () async {
      final runner = _FakeProcessRunner(
        error: ProcessException('dry-devil-kiosk', <String>[]),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.kiosk),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.installed, isFalse);
    });

    test('normalizes an unexpected runner exception', () async {
      final runner = _FakeProcessRunner(error: StateError('boom'));
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadFieldStatusQuery(FieldService.display),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, 'field_status_failed');
      expect(error.details, contains('boom'));
    });
  });

  group('FieldControlRepository.run', () {
    test('runs a poweroff action with the default directory', () async {
      final runner = _FakeProcessRunner();
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(
          service: FieldService.poweroff,
          action: 'poweroff',
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(
        runner.calls.single.executable,
        '/usr/local/sbin/dry-devil-poweroff',
      );
      expect(runner.calls.single.arguments, <String>['poweroff']);
    });

    test(
      'forwards --seconds for pairing and honours a custom directory',
      () async {
        final runner = _FakeProcessRunner();
        final repository = FieldControlRepository(
          processRunner: runner,
          scriptsDirectory: '/opt/sbin',
        );

        final result = await repository.run(
          const RunFieldActionQuery(
            service: FieldService.pairing,
            action: 'on',
            seconds: 60,
          ),
        );

        expect(result.isSuccess, isTrue);
        expect(runner.calls.single.executable, '/opt/sbin/dry-devil-pairing');
        expect(runner.calls.single.arguments, <String>['on', '--seconds=60']);
      },
    );

    test('adds --json when preparing the field', () async {
      final runner = _FakeProcessRunner();
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(
          service: FieldService.field,
          action: 'prepare',
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.calls.single.executable, '/usr/local/sbin/dry-devil-field');
      expect(runner.calls.single.arguments, <String>['prepare', '--json']);
    });

    test('maps exit 2 to InvalidOperation', () async {
      final runner = _FakeProcessRunner(result: _result(exitCode: 2));
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(
          service: FieldService.control,
          action: 'bogus',
        ),
      );

      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull!.code, 'field_action_invalid');
    });

    test('maps exit 3 to NotFound', () async {
      final runner = _FakeProcessRunner(result: _result(exitCode: 3));
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(
          service: FieldService.bluetooth,
          action: 'on',
        ),
      );

      expect(result.errorOrNull, isA<NotFound>());
      expect(result.errorOrNull!.code, 'field_action_unavailable');
    });

    test('maps exit 4 to a permission CouldNotExecute', () async {
      final runner = _FakeProcessRunner(result: _result(exitCode: 4));
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(service: FieldService.terminal, action: 'on'),
      );

      final error = result.errorOrNull!;
      expect(error, isA<CouldNotExecute>());
      expect(error.code, 'field_action_denied');
    });

    test('maps other exits to CouldNotExecute with stderr details', () async {
      final runner = _FakeProcessRunner(
        result: _result(exitCode: 1, stderr: 'boom\n'),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(service: FieldService.kiosk, action: 'on'),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, 'field_action_failed');
      expect(error.details, 'boom');
    });

    test('falls back to the exit code when stderr is empty', () async {
      final runner = _FakeProcessRunner(result: _result(exitCode: 5));
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(service: FieldService.display, action: 'off'),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.details, 'exit_code=5');
    });

    test('normalizes a missing executable', () async {
      final runner = _FakeProcessRunner(
        error: ProcessException('dry-devil-kiosk', <String>[]),
      );
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(service: FieldService.kiosk, action: 'on'),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, 'field_action_failed');
      expect(error.details, contains('dry-devil-kiosk'));
    });

    test('normalizes an unexpected runner exception', () async {
      final runner = _FakeProcessRunner(error: StateError('boom'));
      final repository = FieldControlRepository(processRunner: runner);

      final result = await repository.run(
        const RunFieldActionQuery(service: FieldService.kiosk, action: 'on'),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.code, 'field_action_failed');
      expect(error.details, contains('boom'));
    });
  });
}
