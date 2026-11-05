import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/tls/tls_certificate_provider.dart';

final class _FakeProcessRunner implements IProcessRunner {
  _FakeProcessRunner({this.result, this.onRun});

  final CommandResult? result;
  final Future<CommandResult> Function()? onRun;

  String? executable;
  List<String> arguments = const [];
  int calls = 0;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls++;
    this.executable = executable;
    this.arguments = arguments;
    final callback = onRun;
    if (callback != null) return callback();
    return result ?? const CommandResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    throw UnimplementedError();
  }
}

Future<Directory> _tempDirectory() async {
  final directory = await Directory.systemTemp.createTemp('dry-devil-tls-');
  addTearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });
  return directory;
}

void main() {
  group('TlsCertificateProvider', () {
    test('generates the pair with openssl when it is missing', () async {
      final root = await _tempDirectory();
      final directory = Directory('${root.path}/tls');
      final runner = _FakeProcessRunner();
      final paths = <String>[];
      final provider = TlsCertificateProvider(
        processRunner: runner,
        contextFactory: (certificatePath, keyPath) {
          paths
            ..add(certificatePath)
            ..add(keyPath);
          return SecurityContext();
        },
      );

      final result = await provider.load(directory: directory.path);

      expect(result, isA<Success<SecurityContext>>());
      expect(await directory.exists(), isTrue);
      expect(runner.calls, 1);
      expect(runner.executable, 'openssl');
      expect(runner.arguments, contains('req'));
      expect(runner.arguments, contains('-x509'));
      expect(runner.arguments, contains('-keyout'));
      expect(runner.arguments, contains('-out'));
      expect(runner.arguments, contains('-days'));
      expect(runner.arguments, contains('825'));
      expect(runner.arguments, contains('/CN=dry-devil'));
      expect(
        runner.arguments,
        contains('subjectAltName=DNS:dry-devil,IP:10.42.0.1,IP:127.0.0.1'),
      );
      expect(paths, [
        '${directory.path}/cert.pem',
        '${directory.path}/key.pem',
      ]);
    });

    test('reuses an existing certificate and key', () async {
      final root = await _tempDirectory();
      final directory = Directory('${root.path}/tls');
      await directory.create();
      await File('${directory.path}/cert.pem').writeAsString('cert');
      await File('${directory.path}/key.pem').writeAsString('key');
      final runner = _FakeProcessRunner(
        onRun: () async => throw StateError('should_not_run'),
      );
      final provider = TlsCertificateProvider(
        processRunner: runner,
        contextFactory: (certificatePath, keyPath) => SecurityContext(),
      );

      final result = await provider.load(directory: directory.path);

      expect(result, isA<Success<SecurityContext>>());
      expect(runner.calls, 0);
    });

    test('reports a failed openssl run', () async {
      final root = await _tempDirectory();
      final runner = _FakeProcessRunner(
        result: const CommandResult(exitCode: 1, stdout: '', stderr: 'boom'),
      );
      final provider = TlsCertificateProvider(
        processRunner: runner,
        contextFactory: (certificatePath, keyPath) => SecurityContext(),
      );

      final result = await provider.load(directory: root.path);

      expect(result, isA<Failure<SecurityContext>>());
      expect(
        (result as Failure<SecurityContext>).error.code,
        'tls_certificate_failed',
      );
    });

    test('normalizes an exception thrown by the process runner', () async {
      final root = await _tempDirectory();
      final runner = _FakeProcessRunner(
        onRun: () async => throw StateError('boom'),
      );
      final provider = TlsCertificateProvider(
        processRunner: runner,
        contextFactory: (certificatePath, keyPath) => SecurityContext(),
      );

      final result = await provider.load(directory: root.path);

      final failure = result as Failure<SecurityContext>;
      expect(failure.error.code, 'tls_certificate_failed');
      expect((failure.error as CouldNotExecute).details, contains('boom'));
    });

    test('normalizes invalid PEM material with the default loader', () async {
      final root = await _tempDirectory();
      final directory = Directory('${root.path}/tls');
      await directory.create();
      await File('${directory.path}/cert.pem').writeAsString('not a cert');
      await File('${directory.path}/key.pem').writeAsString('not a key');
      final provider = TlsCertificateProvider(
        processRunner: _FakeProcessRunner(
          onRun: () async => throw StateError('should_not_run'),
        ),
      );

      final result = await provider.load(directory: directory.path);

      expect(result, isA<Failure<SecurityContext>>());
      expect(
        (result as Failure<SecurityContext>).error.code,
        'tls_certificate_failed',
      );
    });
  });
}
