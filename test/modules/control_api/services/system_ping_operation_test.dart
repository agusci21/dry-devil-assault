import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/system_ping_operation.dart';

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

ControlOperationContext _context({
  Map<String, dynamic> arguments = const {},
  List<String>? outputs,
}) {
  return ControlOperationContext(
    arguments: ControlArguments(arguments),
    impactUi: false,
    emitOutput: (stream, data) => outputs?.add('$stream:$data'),
    emitProgress: (percent, message) {},
  );
}

void main() {
  group('SystemPingOperation', () {
    test('describes the ping action', () {
      final operation = SystemPingOperation(_FakeProcessRunner());

      expect(operation.module, 'system');
      expect(operation.action, 'ping');
      expect(operation.descriptor.id, 'ping');
      expect(operation.descriptor.arguments.single.name, 'count');
      expect(operation.descriptor.arguments.single.defaultValue, 3);
      expect(operation.descriptor.arguments.single.min, 1);
      expect(operation.descriptor.arguments.single.max, 10);
    });

    test('runs ping with the requested count and emits its output', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(
          exitCode: 0,
          stdout: 'PING ok\n',
          stderr: 'warning\n',
        ),
      );
      final outputs = <String>[];
      final operation = SystemPingOperation(runner);

      final result = await operation.execute(
        _context(arguments: const {'count': 5}, outputs: outputs),
      );

      expect(result.valueOrNull, {'exitCode': 0});
      expect(runner.runCalls, 1);
      expect(runner.executable, 'ping');
      expect(runner.arguments, ['-c', '5', '127.0.0.1']);
      expect(outputs, ['stdout:PING ok\n', 'stderr:warning\n']);
    });

    test('uses three packets by default', () async {
      final runner = _FakeProcessRunner();

      await SystemPingOperation(runner).execute(_context());

      expect(runner.arguments, ['-c', '3', '127.0.0.1']);
    });

    test('rejects a count outside 1..10 without running', () async {
      final runner = _FakeProcessRunner();

      final result = await SystemPingOperation(runner)
          .execute(_context(arguments: const {'count': 11}));

      expect(result, isA<Failure<Map<String, dynamic>>>());
      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull?.code, 'invalid_argument:count');
      expect(runner.runCalls, 0);
    });

    test('fails with the stderr of a non-zero ping', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(
          exitCode: 1,
          stdout: '',
          stderr: 'unreachable\n',
        ),
      );
      final outputs = <String>[];

      final result = await SystemPingOperation(runner)
          .execute(_context(outputs: outputs));

      expect(result, isA<Failure<Map<String, dynamic>>>());
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error?.code, 'ping_failed');
      expect((error as CouldNotExecute).details, 'unreachable');
      expect(outputs, ['stderr:unreachable\n']);
    });

    test('falls back to the exit code when stderr is empty', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(exitCode: 2, stdout: '', stderr: ' '),
      );

      final result = await SystemPingOperation(runner).execute(_context());

      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect((error as CouldNotExecute).details, 'exit 2');
    });

    test('cancel is a no-op', () {
      final operation = SystemPingOperation(_FakeProcessRunner());

      expect(operation.cancel, returnsNormally);
    });

    test('normalizes a runner exception', () async {
      final runner = _FakeProcessRunner(error: StateError('boom'));

      final result = await SystemPingOperation(runner).execute(_context());

      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error?.code, 'ping_failed');
      expect((error as CouldNotExecute).details, contains('boom'));
    });
  });
}
