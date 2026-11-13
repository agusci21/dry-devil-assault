import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/logging/logging_process_runner.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';

import '../../core/logging/logging_test_helpers.dart';

final class _FakeRunner implements IProcessRunner {
  CommandResult runResult = const CommandResult(
    exitCode: 0,
    stdout: '',
    stderr: '',
  );
  Object? runError;
  IProcessHandle? startHandle;
  Object? startError;
  int runCalls = 0;
  int startCalls = 0;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    runCalls++;
    if (runError != null) throw runError!;
    return runResult;
  }

  @override
  Future<IProcessHandle> start(
    String executable,
    List<String> arguments,
  ) async {
    startCalls++;
    if (startError != null) throw startError!;
    return startHandle!;
  }
}

final class _FakeHandle implements IProcessHandle {
  final StreamController<String> stdout = StreamController<String>.broadcast();
  final StreamController<String> stderr = StreamController<String>.broadcast();
  final Completer<int> exit = Completer<int>();
  int killCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;

  @override
  Stream<String> get stdoutLines => stdout.stream;

  @override
  Stream<String> get stderrLines => stderr.stream;

  @override
  Future<int> get exitCode => exit.future;

  @override
  int? get pid => null;

  @override
  void interrupt() => kill();

  @override
  void kill() => killCalls++;

  @override
  void forceKill() {}

  @override
  void pause() => pauseCalls++;

  @override
  void resume() => resumeCalls++;

  Future<void> finish(int code) async {
    await stderr.close();
    await stdout.close();
    if (!exit.isCompleted) exit.complete(code);
  }
}

void main() {
  test('logs a successful buffered command with duration', () async {
    final runner = _FakeRunner()
      ..runResult = const CommandResult(exitCode: 0, stdout: 'ok', stderr: '');
    final logger = RecordingLogger();
    var now = DateTime.utc(2026, 1, 1);
    final logging = LoggingProcessRunner(
      inner: runner,
      logger: logger,
      clock: () {
        final value = now;
        now = now.add(const Duration(milliseconds: 25));
        return value;
      },
    );

    final result = await logging.run('echo', const ['--password', 'secret']);

    expect(result.isSuccess, isTrue);
    final finish = logger.events('process.finish').single;
    expect(finish.level.name, 'info');
    expect(finish.data['exitCode'], 0);
    expect(finish.data['durationMs'], 25);
    expect(finish.data['args'], ['--password', '***']);
    expect(finish.data.containsKey('stderr'), isFalse);
  });

  test('logs a failed buffered command and truncates long stderr', () async {
    final runner = _FakeRunner()
      ..runResult = CommandResult(exitCode: 2, stdout: '', stderr: 'e' * 5000);
    final logger = RecordingLogger();
    final logging = LoggingProcessRunner(inner: runner, logger: logger);

    await logging.run('nmap', const ['-sS']);

    final finish = logger.events('process.finish').single;
    expect(finish.level.name, 'warning');
    expect(finish.data['exitCode'], 2);
    expect((finish.data['stderr']! as String).length, 4000);
  });

  test('logs and rethrows buffered command failures', () async {
    final runner = _FakeRunner()..runError = StateError('no binary');
    final logger = RecordingLogger();
    final logging = LoggingProcessRunner(inner: runner, logger: logger);

    await expectLater(
      logging.run('nmap', const ['-sS']),
      throwsA(isA<StateError>()),
    );

    final entry = logger.events('process.failed').single;
    expect(entry.message, contains('nmap'));
    expect(entry.data['error'], contains('no binary'));
  });

  test('logs a streamed command, its stderr tail and exit code', () async {
    final handle = _FakeHandle();
    final runner = _FakeRunner()..startHandle = handle;
    final logger = RecordingLogger();
    var now = DateTime.utc(2026, 1, 1);
    final logging = LoggingProcessRunner(
      inner: runner,
      logger: logger,
      maxStderrLines: 2,
      clock: () {
        final value = now;
        now = now.add(const Duration(seconds: 1));
        return value;
      },
    );

    final wrapped = await logging.start('hcxdumptool', ['--password', 'x']);
    final stdout = wrapped.stdoutLines.toList();
    final stderr = wrapped.stderrLines.toList();
    handle.stdout.add('salida');
    handle.stderr
      ..add('linea 1')
      ..add('linea 2')
      ..add('linea 3');
    await handle.finish(1);

    expect(await stdout, ['salida']);
    expect(await stderr, ['linea 1', 'linea 2', 'linea 3']);
    expect(await wrapped.exitCode, 1);
    final finish = logger.events('process.finish').single;
    expect(finish.level.name, 'warning');
    expect(finish.data['stderr'], 'linea 2\nlinea 3');
    expect(finish.data['durationMs'], 1000);
    expect(logger.events('process.start').single.level.name, 'info');
  });

  test('logs a clean streamed exit without stderr', () async {
    final handle = _FakeHandle();
    final runner = _FakeRunner()..startHandle = handle;
    final logger = RecordingLogger();
    final logging = LoggingProcessRunner(inner: runner, logger: logger);

    final wrapped = await logging.start('nmap', const []);
    await handle.finish(0);

    expect(await wrapped.exitCode, 0);
    final finish = logger.events('process.finish').single;
    expect(finish.level.name, 'info');
    expect(finish.data.containsKey('stderr'), isFalse);
  });

  test('logs stop requests and delegates kill', () async {
    final handle = _FakeHandle();
    final runner = _FakeRunner()..startHandle = handle;
    final logger = RecordingLogger();
    final logging = LoggingProcessRunner(inner: runner, logger: logger);

    final wrapped = await logging.start('nmap', const []);
    wrapped.kill();

    expect(handle.killCalls, 1);
    final stop = logger.events('process.stop').single;
    expect(stop.level.name, 'warning');
    expect(stop.data['executable'], 'nmap');
    await handle.finish(0);
  });

  test('logs interrupt requests and delegates interrupt', () async {
    final handle = _FakeHandle();
    final runner = _FakeRunner()..startHandle = handle;
    final logger = RecordingLogger();
    final logging = LoggingProcessRunner(inner: runner, logger: logger);

    final wrapped = await logging.start('airodump-ng', const []);
    wrapped.interrupt();

    expect(handle.killCalls, 1);
    final stop = logger.events('process.stop').single;
    expect(stop.level.name, 'warning');
    expect(stop.message, contains('Interrumpiendo'));
    expect(stop.data['executable'], 'airodump-ng');
    await handle.finish(0);
  });

  test('delegates pause and resume exactly once', () async {
    final handle = _FakeHandle();
    final runner = _FakeRunner()..startHandle = handle;
    final logger = RecordingLogger();
    final logging = LoggingProcessRunner(inner: runner, logger: logger);

    final wrapped = await logging.start('hashcat', const []);
    wrapped.pause();
    wrapped.resume();

    expect(handle.pauseCalls, 1);
    expect(handle.resumeCalls, 1);
    await handle.finish(0);
  });

  test('logs and rethrows start failures', () async {
    final runner = _FakeRunner()..startError = StateError('not found');
    final logger = RecordingLogger();
    final logging = LoggingProcessRunner(inner: runner, logger: logger);

    await expectLater(
      logging.start('nmap', const []),
      throwsA(isA<StateError>()),
    );

    expect(
      logger.events('process.failed').single.data['error'],
      contains('not found'),
    );
  });
}
