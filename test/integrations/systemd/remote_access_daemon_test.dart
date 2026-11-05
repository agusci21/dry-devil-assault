import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/systemd/remote_access_daemon.dart';

final class _FakeProcessRunner implements IProcessRunner {
  CommandResult output = const CommandResult(
    exitCode: 0,
    stdout: '',
    stderr: '',
  );
  Object? failure;
  int calls = 0;
  String? lastExecutable;
  List<String>? lastArguments;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls++;
    lastExecutable = executable;
    lastArguments = arguments;
    final error = failure;
    if (error != null) throw error;
    return output;
  }

  @override
  Future<IProcessHandle> start(
    String executable,
    List<String> arguments,
  ) async {
    throw UnimplementedError();
  }
}

CommandResult _result(int exitCode, {String stdout = '', String stderr = ''}) {
  return CommandResult(exitCode: exitCode, stdout: stdout, stderr: stderr);
}

void main() {
  late _FakeProcessRunner runner;
  late RemoteAccessDaemon daemon;

  setUp(() {
    runner = _FakeProcessRunner();
    daemon = RemoteAccessDaemon(processRunner: runner);
  });

  group('isInstalled', () {
    test('is true when systemd knows the unit', () async {
      runner.output = _result(0, stdout: 'loaded\n');

      expect(await daemon.isInstalled(), isTrue);
      expect(runner.lastExecutable, 'systemctl');
      expect(runner.lastArguments, [
        'show',
        '-p',
        'LoadState',
        '--value',
        'dry-devil-control.service',
      ]);
    });

    test('is false for not-found', () async {
      runner.output = _result(0, stdout: 'not-found\n');

      expect(await daemon.isInstalled(), isFalse);
    });

    test('is false when systemctl fails', () async {
      runner.output = _result(1, stderr: 'no systemd');

      expect(await daemon.isInstalled(), isFalse);
    });

    test('is false when the runner throws', () async {
      runner.failure = StateError('boom');

      expect(await daemon.isInstalled(), isFalse);
    });
  });

  group('isActive', () {
    test('is true when the unit is active', () async {
      runner.output = _result(0);

      expect(await daemon.isActive(), isTrue);
    });

    test('is false when the unit is inactive', () async {
      runner.output = _result(3);

      expect(await daemon.isActive(), isFalse);
    });

    test('is false when the runner throws', () async {
      runner.failure = StateError('boom');

      expect(await daemon.isActive(), isFalse);
    });
  });

  group('restart', () {
    test('restarts the unit', () async {
      final result = await daemon.restart();

      expect(result, const Success<void>(null));
      expect(runner.lastArguments, ['restart', 'dry-devil-control.service']);
    });

    test('maps stderr to CouldNotExecute', () async {
      runner.output = _result(1, stderr: 'unit failed');

      final result = await daemon.restart();

      expect(result, isA<Failure<void>>());
      final error = (result as Failure<void>).error;
      expect(error, isA<CouldNotExecute>());
      expect((error as CouldNotExecute).details, 'unit failed');
    });

    test('falls back to the exit code without stderr', () async {
      runner.output = _result(5);

      final result = await daemon.restart();

      expect(result, isA<Failure<void>>());
      expect(
        ((result as Failure<void>).error as CouldNotExecute).details,
        'exit_code=5',
      );
    });

    test('normalizes a thrown exception', () async {
      runner.failure = StateError('boom');

      final result = await daemon.restart();

      expect(result, isA<Failure<void>>());
      expect((result as Failure<void>).error, isA<CouldNotExecute>());
    });
  });

  group('isPortListening', () {
    test('uses the injected probe', () async {
      final port = <int>[];
      final probed = RemoteAccessDaemon(
        processRunner: runner,
        portProbe: (value) async {
          port.add(value);
          return true;
        },
      );

      expect(await probed.isPortListening(8766), isTrue);
      expect(port, [8766]);
    });

    test('returns false when the injected probe fails', () async {
      final probed = RemoteAccessDaemon(
        processRunner: runner,
        portProbe: (_) async => false,
      );

      expect(await probed.isPortListening(8766), isFalse);
    });

    test('returns false for a closed default port', () async {
      expect(await daemon.isPortListening(0), isFalse);
    });

    test('detects a real listening socket', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      expect(await daemon.isPortListening(server.port), isTrue);
    });
  });

  test('exposes the packaged unit name', () {
    expect(RemoteAccessDaemon.defaultUnitName, 'dry-devil-control.service');
  });
}
