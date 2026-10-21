import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/process/process_runner.dart';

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
  });
}
