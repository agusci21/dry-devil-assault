import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/security/i_token_generator.dart';
import 'package:dry_devil/integrations/systemd/i_remote_access_daemon.dart';
import 'package:dry_devil/modules/control_api/services/control_http/i_control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_input.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_output.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/i_remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/stop/stop_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/remote_access_runtime.dart';

const RemoteAccessConfig _off = RemoteAccessConfig();
const RemoteAccessConfig _on = RemoteAccessConfig(
  enabled: true,
  authEnabled: true,
  httpPort: 8766,
  httpsPort: 8767,
);

final class _FakeRemoteAccessService implements IRemoteAccessService {
  ReadRemoteAccessOutput readOutput = const ReadRemoteAccessSuccess(_off);
  SetRemoteAccessOutput? setOutput;
  Object? readError;
  Object? setError;
  int readCalls = 0;
  final List<RemoteAccessConfig> saved = <RemoteAccessConfig>[];

  @override
  Future<ReadRemoteAccessOutput> read(ReadRemoteAccessInput input) async {
    readCalls++;
    final failure = readError;
    if (failure != null) throw failure;
    return readOutput;
  }

  @override
  Future<SetRemoteAccessOutput> set(SetRemoteAccessInput input) async {
    saved.add(input.config);
    final failure = setError;
    if (failure != null) throw failure;
    return setOutput ??
        SetRemoteAccessSuccess(config: input.config, persisted: true);
  }

  @override
  Future<RegenerateTokenOutput> regenerateToken(
    RegenerateTokenInput input,
  ) async {
    throw UnimplementedError();
  }
}

final class _FakeControlHttpServer implements IControlHttpServer {
  @override
  bool isRunning = false;

  @override
  int? port;

  @override
  String? scheme;

  StartControlHttpOutput startOutput = const StartControlHttpSuccess(
    port: 8766,
    scheme: 'http',
  );
  Object? startError;
  Object? stopError;
  int startCalls = 0;
  int stopCalls = 0;
  final List<StartControlHttpInput> starts = <StartControlHttpInput>[];

  @override
  Future<StartControlHttpOutput> start(StartControlHttpInput input) async {
    startCalls++;
    starts.add(input);
    final failure = startError;
    if (failure != null) throw failure;
    final output = startOutput;
    if (output is StartControlHttpSuccess) {
      isRunning = true;
      port = output.port;
      scheme = output.scheme;
    }
    return output;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    final failure = stopError;
    if (failure != null) throw failure;
    isRunning = false;
    port = null;
    scheme = null;
  }
}

final class _FakeDaemon implements IRemoteAccessDaemon {
  bool installed = true;
  bool active = true;
  bool listening = false;
  int falseProbes = 0;
  Result<void> restartResult = const Success<void>(null);
  int restartCalls = 0;
  final List<int> probedPorts = <int>[];

  @override
  Future<bool> isInstalled() async => installed;

  @override
  Future<bool> isActive() async => active;

  @override
  Future<Result<void>> restart() async {
    restartCalls++;
    return restartResult;
  }

  @override
  Future<bool> isPortListening(int port) async {
    probedPorts.add(port);
    if (falseProbes > 0) {
      falseProbes--;
      return false;
    }
    return listening;
  }
}

final class _FakeTokenGenerator implements ITokenGenerator {
  String token = 'generated-token';
  int calls = 0;

  @override
  String generate() {
    calls++;
    return token;
  }
}

void main() {
  late _FakeRemoteAccessService service;
  late _FakeControlHttpServer server;
  late _FakeTokenGenerator tokens;
  late RemoteAccessRuntime runtime;

  setUp(() {
    service = _FakeRemoteAccessService();
    server = _FakeControlHttpServer();
    tokens = _FakeTokenGenerator();
    runtime = RemoteAccessRuntime(
      remoteAccess: service,
      server: server,
      tokenGenerator: tokens,
    );
  });

  group('RemoteAccessRuntime.status', () {
    test('reports the running listener and the persisted config', () async {
      server
        ..isRunning = true
        ..port = 8766
        ..scheme = 'http';
      service.readOutput = const ReadRemoteAccessSuccess(_on);

      final output = await runtime.status(const RemoteApiStatusInput());

      expect(
        output,
        const RemoteApiStatusSuccess(
          RemoteApiStatus(
            running: true,
            port: 8766,
            scheme: 'http',
            config: _on,
          ),
        ),
      );
      expect(service.readCalls, 1);
    });

    test('maps a read failure', () async {
      const error = CouldNotExecute('remote_access_read_failed');
      service.readOutput = const ReadRemoteAccessFailed(error);

      final output = await runtime.status(const RemoteApiStatusInput());

      expect(output, const RemoteApiStatusFailed(error));
    });

    test('normalizes a thrown exception', () async {
      service.readError = StateError('boom');

      final output = await runtime.status(const RemoteApiStatusInput());

      expect(output, isA<RemoteApiStatusFailed>());
      expect((output as RemoteApiStatusFailed).error, isA<UnexpectedError>());
    });
  });

  group('RemoteAccessRuntime.apply', () {
    test('disabled stops and persists without starting', () async {
      server
        ..isRunning = true
        ..port = 8766
        ..scheme = 'http';
      service.readOutput = const ReadRemoteAccessSuccess(_off);

      final output = await runtime.apply(const ApplyRemoteAccessInput(_off));

      expect(server.stopCalls, 1);
      expect(server.startCalls, 0);
      expect(service.saved, [_off]);
      expect(
        output,
        const RemoteApiStatusSuccess(RemoteApiStatus(config: _off)),
      );
    });

    test('disabled maps a persistence failure', () async {
      const error = InvalidOperation('remote_ports_must_differ');
      service.setOutput = const SetRemoteAccessFailed(error);

      final output = await runtime.apply(const ApplyRemoteAccessInput(_off));

      expect(output, const RemoteApiStatusFailed(error));
      expect(server.startCalls, 0);
    });

    test('enabled without token generates and persists it', () async {
      final output = await runtime.apply(const ApplyRemoteAccessInput(_on));

      expect(tokens.calls, 1);
      final expected = _on.copyWith(token: tokens.token);
      expect(service.saved, [expected]);
      expect(server.startCalls, 1);
      final start = server.starts.single;
      expect(start.port, 8766);
      expect(start.useTls, isFalse);
      expect(start.requireAuth, isTrue);
      expect(start.token, tokens.token);
      expect(start.bindAddress, '0.0.0.0');
      expect(start.tlsDirectory, RemoteAccessRuntime.defaultTlsDirectory);
      expect(
        output,
        RemoteApiStatusSuccess(
          RemoteApiStatus(
            running: true,
            port: 8766,
            scheme: 'http',
            config: expected,
          ),
        ),
      );
    });

    test(
      'enabled with an existing token does not generate a new one',
      () async {
        const config = RemoteAccessConfig(enabled: true, token: 'kept');

        await runtime.apply(const ApplyRemoteAccessInput(config));

        expect(tokens.calls, 0);
        expect(server.starts.single.token, 'kept');
      },
    );

    test(
      'https uses the https port, TLS and the configured directory',
      () async {
        server.startOutput = const StartControlHttpSuccess(
          port: 8767,
          scheme: 'https',
        );
        final custom = RemoteAccessRuntime(
          remoteAccess: service,
          server: server,
          tokenGenerator: tokens,
          tlsDirectory: '/tmp/tls',
        );

        final output = await custom.apply(
          const ApplyRemoteAccessInput(
            RemoteAccessConfig(
              enabled: true,
              httpsEnabled: true,
              token: 'secret',
            ),
          ),
        );

        final start = server.starts.single;
        expect(start.port, 8767);
        expect(start.useTls, isTrue);
        expect(start.tlsDirectory, '/tmp/tls');
        expect(
          output,
          const RemoteApiStatusSuccess(
            RemoteApiStatus(
              running: true,
              port: 8767,
              scheme: 'https',
              config: RemoteAccessConfig(
                enabled: true,
                httpsEnabled: true,
                token: 'secret',
              ),
            ),
          ),
        );
      },
    );

    test('auth disabled keeps the empty token and disables auth', () async {
      const config = RemoteAccessConfig(enabled: true, authEnabled: false);

      await runtime.apply(const ApplyRemoteAccessInput(config));

      expect(tokens.calls, 0);
      expect(server.starts.single.requireAuth, isFalse);
      expect(server.starts.single.token, isEmpty);
    });

    test('restarts a running listener', () async {
      server
        ..isRunning = true
        ..port = 8766
        ..scheme = 'http';

      await runtime.apply(const ApplyRemoteAccessInput(_on));

      expect(server.stopCalls, 1);
      expect(server.startCalls, 1);
    });

    test('maps a persistence failure', () async {
      const error = InvalidOperation('remote_ports_must_differ');
      service.setOutput = const SetRemoteAccessFailed(error);

      final output = await runtime.apply(const ApplyRemoteAccessInput(_on));

      expect(output, const RemoteApiStatusFailed(error));
      expect(server.startCalls, 0);
    });

    test('maps a start failure', () async {
      const error = CouldNotExecute('control_bind_failed');
      server.startOutput = const StartControlHttpFailed(error);

      final output = await runtime.apply(const ApplyRemoteAccessInput(_on));

      expect(output, const RemoteApiStatusFailed(error));
      expect(server.startCalls, 1);
    });

    test('normalizes a thrown exception', () async {
      service.setError = StateError('boom');

      final output = await runtime.apply(const ApplyRemoteAccessInput(_on));

      expect(output, isA<RemoteApiStatusFailed>());
      expect((output as RemoteApiStatusFailed).error, isA<UnexpectedError>());
    });
  });

  group('RemoteAccessRuntime.stop', () {
    test('stops the listener and returns the persisted config', () async {
      server
        ..isRunning = true
        ..port = 8766
        ..scheme = 'http';
      service.readOutput = const ReadRemoteAccessSuccess(_on);

      final output = await runtime.stop(const StopRemoteAccessInput());

      expect(server.stopCalls, 1);
      expect(
        output,
        const RemoteApiStatusSuccess(RemoteApiStatus(config: _on)),
      );
    });

    test('maps a read failure', () async {
      const error = CouldNotExecute('remote_access_read_failed');
      service.readOutput = const ReadRemoteAccessFailed(error);

      final output = await runtime.stop(const StopRemoteAccessInput());

      expect(output, const RemoteApiStatusFailed(error));
    });

    test('normalizes a thrown exception', () async {
      server.stopError = StateError('boom');

      final output = await runtime.stop(const StopRemoteAccessInput());

      expect(output, isA<RemoteApiStatusFailed>());
      expect((output as RemoteApiStatusFailed).error, isA<UnexpectedError>());
    });
  });

  group('RemoteAccessRuntime with the field daemon', () {
    late _FakeDaemon daemon;
    late RemoteAccessRuntime delegated;

    setUp(() {
      daemon = _FakeDaemon();
      delegated = RemoteAccessRuntime(
        remoteAccess: service,
        server: server,
        tokenGenerator: tokens,
        daemon: daemon,
        daemonProbeAttempts: 1,
        daemonProbeInterval: Duration.zero,
      );
    });

    test('status reports an externally served listener', () async {
      daemon.listening = true;
      service.readOutput = const ReadRemoteAccessSuccess(_on);

      final output = await delegated.status(const RemoteApiStatusInput());

      expect(
        output,
        const RemoteApiStatusSuccess(
          RemoteApiStatus(
            running: true,
            port: 8766,
            scheme: 'http',
            config: _on,
          ),
        ),
      );
      expect(daemon.probedPorts, [8766]);
      expect(server.startCalls, 0);
    });

    test('status reports stopped when the daemon is not listening', () async {
      daemon.listening = false;
      service.readOutput = const ReadRemoteAccessSuccess(_on);

      final output = await delegated.status(const RemoteApiStatusInput());

      expect(
        output,
        const RemoteApiStatusSuccess(RemoteApiStatus(config: _on)),
      );
    });

    test('apply delegates to the daemon without binding in-process', () async {
      daemon.listening = true;

      final output = await delegated.apply(const ApplyRemoteAccessInput(_on));

      expect(output, isA<RemoteApiStatusSuccess>());
      expect((output as RemoteApiStatusSuccess).status.running, isTrue);
      expect(daemon.restartCalls, 1);
      expect(server.startCalls, 0);
      expect(service.saved, hasLength(1));
    });

    test('apply uses the HTTPS port when delegating', () async {
      daemon.listening = true;
      const https = RemoteAccessConfig(
        enabled: true,
        httpsEnabled: true,
        authEnabled: true,
        token: 'abc',
        httpPort: 8766,
        httpsPort: 8767,
      );

      final output = await delegated.apply(const ApplyRemoteAccessInput(https));

      expect(
        (output as RemoteApiStatusSuccess).status,
        const RemoteApiStatus(
          running: true,
          port: 8767,
          scheme: 'https',
          config: https,
        ),
      );
      expect(daemon.probedPorts, [8767]);
    });

    test('apply falls back to the local listener when restart fails', () async {
      daemon.restartResult = const Failure<void>(
        CouldNotExecute('remote_daemon_restart_failed'),
      );

      final output = await delegated.apply(const ApplyRemoteAccessInput(_on));

      expect(output, isA<RemoteApiStatusSuccess>());
      expect(server.startCalls, 1);
      expect(daemon.restartCalls, 1);
    });

    test('apply falls back when the daemon never starts listening', () async {
      daemon.listening = false;

      final output = await delegated.apply(const ApplyRemoteAccessInput(_on));

      expect(output, isA<RemoteApiStatusSuccess>());
      expect(server.startCalls, 1);
    });

    test('apply waits for the daemon to bind before falling back', () async {
      daemon
        ..listening = true
        ..falseProbes = 2;
      final patient = RemoteAccessRuntime(
        remoteAccess: service,
        server: server,
        tokenGenerator: tokens,
        daemon: daemon,
        daemonProbeAttempts: 5,
        daemonProbeInterval: Duration.zero,
      );

      final output = await patient.apply(const ApplyRemoteAccessInput(_on));

      expect((output as RemoteApiStatusSuccess).status.running, isTrue);
      expect(daemon.probedPorts, [8766, 8766, 8766]);
      expect(server.startCalls, 0);
    });

    test('apply does not delegate when the unit is not installed', () async {
      daemon.installed = false;

      await delegated.apply(const ApplyRemoteAccessInput(_on));

      expect(daemon.restartCalls, 0);
      expect(server.startCalls, 1);
    });

    test(
      'disabling restarts the daemon and keeps the server stopped',
      () async {
        server
          ..isRunning = true
          ..port = 8766
          ..scheme = 'http';

        await delegated.apply(const ApplyRemoteAccessInput(_off));

        expect(server.stopCalls, 1);
        expect(daemon.restartCalls, 1);
        expect(server.startCalls, 0);
      },
    );

    test('stop restarts the daemon so it stops serving', () async {
      service.readOutput = const ReadRemoteAccessSuccess(_on);

      await delegated.stop(const StopRemoteAccessInput());

      expect(server.stopCalls, 1);
      expect(daemon.restartCalls, 1);
    });

    test('does not restart a missing daemon on stop', () async {
      daemon.installed = false;
      service.readOutput = const ReadRemoteAccessSuccess(_on);

      await delegated.stop(const StopRemoteAccessInput());

      expect(daemon.restartCalls, 0);
    });
  });

  group('RemoteAccessRuntime contracts', () {
    test('inputs compare by value', () {
      expect(RemoteApiStatusInput(), isA<RemoteApiStatusInput>());
      expect(StopRemoteAccessInput(), isA<StopRemoteAccessInput>());
      expect(const RemoteApiStatusInput(), const RemoteApiStatusInput());
      expect(
        const ApplyRemoteAccessInput(_on),
        const ApplyRemoteAccessInput(_on),
      );
      expect(const StopRemoteAccessInput(), const StopRemoteAccessInput());
      expect(
        const ApplyRemoteAccessInput(_on),
        isNot(const ApplyRemoteAccessInput(_off)),
      );
    });

    test('uses the default TLS directory', () {
      expect(runtime.tlsDirectory, '/etc/dry-devil/tls');
    });
  });
}
