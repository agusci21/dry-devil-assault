import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/process/process_runner.dart';

final class _FakeHandle implements IProcessHandle {
  final StreamController<String> stdoutController =
      StreamController<String>.broadcast();
  final StreamController<String> stderrController =
      StreamController<String>.broadcast();
  final Completer<int> exitCompleter = Completer<int>();
  int killCalls = 0;

  @override
  Stream<String> get stdoutLines => stdoutController.stream;

  @override
  Stream<String> get stderrLines => stderrController.stream;

  @override
  Future<int> get exitCode => exitCompleter.future;

  @override
  void interrupt() => kill();

  @override
  void kill() => killCalls++;
}

void main() {
  group('CommandResult', () {
    test('isSuccess reflects exit code', () {
      expect(
        const CommandResult(exitCode: 0, stdout: '', stderr: '').isSuccess,
        isTrue,
      );
      expect(
        const CommandResult(exitCode: 1, stdout: '', stderr: '').isSuccess,
        isFalse,
      );
    });

    test('stdoutTrimmed strips surrounding whitespace', () {
      const r = CommandResult(exitCode: 0, stdout: '  hello \n', stderr: '');
      expect(r.stdoutTrimmed, 'hello');
    });

    test('stderrTrimmed strips surrounding whitespace', () {
      const r = CommandResult(exitCode: 0, stdout: '', stderr: '  error \n');
      expect(r.stderrTrimmed, 'error');
    });
  });

  group('ProcessRunner', () {
    test('maps a string stdout/stderr from the executor', () async {
      final runner = ProcessRunner(
        processRun: (e, a) async => ProcessResult(1, 0, 'hello', 'err'),
      );
      final result = await runner.run('x', const []);
      expect(result.exitCode, 0);
      expect(result.stdout, 'hello');
      expect(result.stderr, 'err');
    });

    test('maps a null stdout/stderr to empty strings', () async {
      final runner = ProcessRunner(
        processRun: (e, a) async => ProcessResult(1, 0, null, null),
      );
      final result = await runner.run('x', const []);
      expect(result.stdout, '');
      expect(result.stderr, '');
    });

    test('maps non-string output through toString', () async {
      final runner = ProcessRunner(
        processRun: (e, a) async => ProcessResult(1, 0, [1, 2, 3], 42),
      );
      final result = await runner.run('x', const []);
      expect(result.stdout, '[1, 2, 3]');
      expect(result.stderr, '42');
    });

    test('default executor runs a real command', () async {
      final runner = ProcessRunner();
      final result = await runner.run('echo', const ['hi']);
      expect(result.isSuccess, isTrue);
      expect(result.stdoutTrimmed, 'hi');
    });

    test('default executor runs with "/" as working directory', () async {
      final runner = ProcessRunner();
      final result = await runner.run('pwd', const []);
      expect(result.isSuccess, isTrue);
      expect(result.stdoutTrimmed, '/');
    });

    test('injected executor still receives exactly two arguments', () async {
      String? executable;
      List<String>? arguments;
      final runner = ProcessRunner(
        processRun: (e, a) async {
          executable = e;
          arguments = a;
          return ProcessResult(0, 0, '', '');
        },
      );

      await runner.run('nmap', const ['-sS', 'x']);

      expect(executable, 'nmap');
      expect(arguments, ['-sS', 'x']);
    });
  });

  group('ProcessRunner.start', () {
    test('uses the injected streaming executor', () async {
      final handle = _FakeHandle();
      String? executable;
      List<String>? arguments;
      final runner = ProcessRunner(
        processStart: (e, a) async {
          executable = e;
          arguments = a;
          return handle;
        },
      );

      final started = await runner.start('nmap', const ['-sS', 'x']);

      expect(started, same(handle));
      expect(executable, 'nmap');
      expect(arguments, ['-sS', 'x']);
    });

    test('streams real stdout and stderr line by line', () async {
      final runner = ProcessRunner();
      final handle = await runner.start('sh', const [
        '-c',
        'echo out; echo err >&2',
      ]);

      final stdout = handle.stdoutLines.toList();
      final stderr = handle.stderrLines.toList();
      expect(await stdout, ['out']);
      expect(await stderr, ['err']);
      expect(await handle.exitCode, 0);
      handle.kill();
    });

    test(
      'default streaming executor runs with "/" as working directory',
      () async {
        final runner = ProcessRunner();
        final handle = await runner.start('pwd', const []);

        expect(await handle.stdoutLines.toList(), ['/']);
        expect(await handle.exitCode, 0);
        handle.kill();
      },
    );

    test('kill terminates a real process', () async {
      final runner = ProcessRunner();
      final handle = await runner.start('sh', const ['-c', 'sleep 5']);

      handle.kill();
      final code = await handle.exitCode;

      expect(code, isNot(0));
    });

    test('interrupt terminates a real process with SIGINT', () async {
      final runner = ProcessRunner();
      final handle = await runner.start('sh', const ['-c', 'sleep 5']);

      handle.interrupt();
      final code = await handle.exitCode;

      expect(code, isNot(0));
    });

    test('interrupt force-kills a process that ignores SIGINT', () async {
      final runner = ProcessRunner();
      final handle = await runner.start('sh', const [
        '-c',
        'trap "" INT TERM; sleep 10',
      ]);

      handle.interrupt();
      final code = await handle.exitCode.timeout(const Duration(seconds: 8));

      expect(code, isNot(0));
    });
  });
}
