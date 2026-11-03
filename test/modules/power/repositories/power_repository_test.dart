import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/repositories/power/power_repository.dart';
import 'package:dry_devil/modules/power/repositories/power/query/power_action_query.dart';

final class _FakeProcessRunner implements IProcessRunner {
  _FakeProcessRunner({this.result, this.error});

  CommandResult? result;
  Object? error;
  int runCalls = 0;
  String? executable;
  List<String>? arguments;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    runCalls++;
    this.executable = executable;
    this.arguments = List<String>.from(arguments);
    if (error != null) throw error!;
    return result ?? const CommandResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) =>
      throw UnimplementedError();
}

void main() {
  group('PowerRepository', () {
    test('runs systemctl poweroff for shutdown', () async {
      final runner = _FakeProcessRunner();
      final repository = PowerRepository(processRunner: runner);

      final result = await repository.run(
        const PowerActionQuery(PowerAction.shutdown),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.executable, 'systemctl');
      expect(runner.arguments, ['poweroff']);
    });

    test('runs systemctl reboot for reboot', () async {
      final runner = _FakeProcessRunner();
      final repository = PowerRepository(processRunner: runner);

      final result = await repository.run(
        const PowerActionQuery(PowerAction.reboot),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.executable, 'systemctl');
      expect(runner.arguments, ['reboot']);
    });

    test('restarts the app service for restartApp', () async {
      final runner = _FakeProcessRunner();
      final repository = PowerRepository(processRunner: runner);

      final result = await repository.run(
        const PowerActionQuery(PowerAction.restartApp),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.executable, 'systemctl');
      expect(runner.arguments, ['restart', 'dry_devil.service']);
    });

    test(
      'returns a Failure with stderr when the exit code is not zero',
      () async {
        final runner = _FakeProcessRunner(
          result: const CommandResult(
            exitCode: 1,
            stdout: '',
            stderr: 'Access denied\n',
          ),
        );
        final repository = PowerRepository(processRunner: runner);

        final result = await repository.run(
          const PowerActionQuery(PowerAction.reboot),
        );

        expect(result.isFailure, isTrue);
        final error = result.errorOrNull;
        expect(error, isA<CouldNotExecute>());
        expect(error!.code, 'power_action_failed');
        expect((error as CouldNotExecute).details, 'Access denied');
      },
    );

    test('falls back to the exit code when stderr is empty', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(exitCode: 2, stdout: '', stderr: '  '),
      );
      final repository = PowerRepository(processRunner: runner);

      final result = await repository.run(
        const PowerActionQuery(PowerAction.shutdown),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.details, 'exit_code=2');
    });

    test('normalizes a thrown runner exception', () async {
      final runner = _FakeProcessRunner(error: StateError('boom'));
      final repository = PowerRepository(processRunner: runner);

      final result = await repository.run(
        const PowerActionQuery(PowerAction.shutdown),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error!.code, 'power_action_failed');
      expect((error as CouldNotExecute).details, contains('boom'));
    });
  });
}
