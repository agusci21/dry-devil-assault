import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/security/i_token_generator.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_input.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_output.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/remote_provisioning_service.dart';

final class _FakeSettingsStore implements ISettingsStore {
  _FakeSettingsStore([this.values]);

  Map<String, Object?>? values;
  Exception? readError;
  Exception? writeError;
  int readCalls = 0;
  int writeCalls = 0;
  Map<String, Object?>? written;

  @override
  Future<Map<String, Object?>?> read() async {
    readCalls++;
    if (readError != null) throw readError!;
    return values;
  }

  @override
  Future<void> write(Map<String, Object?> values) async {
    writeCalls++;
    if (writeError != null) throw writeError!;
    written = values;
    this.values = values;
  }
}

final class _FakeTokenGenerator implements ITokenGenerator {
  final String token = 'generated-token';
  int calls = 0;

  @override
  String generate() {
    calls++;
    return token;
  }
}

RemoteProvisioningService _service({
  _FakeSettingsStore? store,
  _FakeTokenGenerator? generator,
}) {
  return RemoteProvisioningService(
    store: store ?? _FakeSettingsStore(),
    tokenGenerator: generator ?? _FakeTokenGenerator(),
  );
}

void main() {
  group('RemoteProvisioningService.provision', () {
    test('enables the API and generates a token when missing', () async {
      final store = _FakeSettingsStore(<String, Object?>{'logLevel': 'debug'});
      final generator = _FakeTokenGenerator();
      final service = _service(store: store, generator: generator);

      final output = await service.provision(
        const ProvisionRemoteInput(enabled: true),
      );

      expect(output, isA<ProvisionRemoteSuccess>());
      final success = output as ProvisionRemoteSuccess;
      expect(success.config.enabled, isTrue);
      expect(success.config.authEnabled, isTrue);
      expect(success.config.token, 'generated-token');
      expect(success.config.httpPort, 8766);
      expect(success.config.httpsPort, 8767);
      expect(success.tokenGenerated, isTrue);
      expect(generator.calls, 1);
      expect(store.readCalls, 1);
      expect(store.writeCalls, 1);
      expect(store.written?['remoteApiEnabled'], isTrue);
      expect(store.written?['remoteAuthEnabled'], isTrue);
      expect(store.written?['remoteApiToken'], 'generated-token');
      expect(store.written?['remoteHttpPort'], 8766);
      expect(store.written?['remoteHttpsPort'], 8767);
      expect(store.written?['logLevel'], 'debug');
    });

    test('keeps an existing token', () async {
      final store = _FakeSettingsStore(<String, Object?>{
        'remoteApiToken': 'existing-token',
      });
      final generator = _FakeTokenGenerator();
      final service = _service(store: store, generator: generator);

      final output = await service.provision(
        const ProvisionRemoteInput(enabled: true),
      );

      final success = output as ProvisionRemoteSuccess;
      expect(success.config.token, 'existing-token');
      expect(success.tokenGenerated, isFalse);
      expect(generator.calls, 0);
      expect(store.written?['remoteApiToken'], 'existing-token');
    });

    test('disables the API without deleting the token', () async {
      final store = _FakeSettingsStore(<String, Object?>{
        'remoteApiEnabled': true,
        'remoteApiToken': 'keep-me',
      });
      final generator = _FakeTokenGenerator();
      final service = _service(store: store, generator: generator);

      final output = await service.provision(
        const ProvisionRemoteInput(enabled: false),
      );

      final success = output as ProvisionRemoteSuccess;
      expect(success.config.enabled, isFalse);
      expect(success.config.token, 'keep-me');
      expect(success.config.authEnabled, isTrue);
      expect(success.tokenGenerated, isFalse);
      expect(generator.calls, 0);
      expect(store.written?['remoteApiEnabled'], isFalse);
      expect(store.written?['remoteApiToken'], 'keep-me');
    });

    test(
      'reads the configuration without writing when enabled is null',
      () async {
        final store = _FakeSettingsStore(<String, Object?>{
          'remoteApiEnabled': true,
          'remoteApiToken': 'existing-token',
        });
        final generator = _FakeTokenGenerator();
        final service = _service(store: store, generator: generator);

        final output = await service.provision(const ProvisionRemoteInput());

        final success = output as ProvisionRemoteSuccess;
        expect(success.config.enabled, isTrue);
        expect(success.config.token, 'existing-token');
        expect(success.tokenGenerated, isFalse);
        expect(generator.calls, 0);
        expect(store.written, isNull);
      },
    );

    test('uses the defaults when settings are null', () async {
      final store = _FakeSettingsStore();
      final generator = _FakeTokenGenerator();
      final service = _service(store: store, generator: generator);

      final output = await service.provision(
        const ProvisionRemoteInput(enabled: true),
      );

      final success = output as ProvisionRemoteSuccess;
      expect(success.config.enabled, isTrue);
      expect(success.config.httpsEnabled, isFalse);
      expect(success.config.authEnabled, isTrue);
      expect(success.config.token, 'generated-token');
      expect(success.config.httpPort, 8766);
      expect(success.config.httpsPort, 8767);
      expect(success.tokenGenerated, isTrue);
      expect(store.written?['schemaVersion'], 1);
      expect(store.written?['logLevel'], 'info');
    });

    test(
      'returns a normalized failure when the store cannot be read',
      () async {
        final store = _FakeSettingsStore()..readError = Exception('read boom');
        final generator = _FakeTokenGenerator();
        final service = _service(store: store, generator: generator);

        final output = await service.provision(
          const ProvisionRemoteInput(enabled: true),
        );

        expect(output, isA<ProvisionRemoteFailed>());
        final error = (output as ProvisionRemoteFailed).error;
        expect(error, isA<CouldNotExecute>());
        expect(error.code, 'remote_provision_failed');
        expect(error.message, contains('read boom'));
        expect(generator.calls, 0);
        expect(store.writeCalls, 0);
      },
    );

    test('returns a normalized failure when the store cannot write', () async {
      final store = _FakeSettingsStore()..writeError = Exception('write boom');
      final generator = _FakeTokenGenerator();
      final service = _service(store: store, generator: generator);

      final output = await service.provision(
        const ProvisionRemoteInput(enabled: true),
      );

      expect(output, isA<ProvisionRemoteFailed>());
      final error = (output as ProvisionRemoteFailed).error;
      expect(error, isA<CouldNotExecute>());
      expect(error.code, 'remote_provision_failed');
      expect(error.message, contains('write boom'));
      expect(generator.calls, 1);
      expect(store.writeCalls, 1);
      expect(store.written, isNull);
    });
  });

  group('Provisioning I/O value objects', () {
    test('exposes a value input', () {
      expect(ProvisionRemoteInput(), isA<ProvisionRemoteInput>());
      expect(
        ProvisionRemoteInput(enabled: true),
        ProvisionRemoteInput(enabled: true),
      );
    });

    test('are equatable', () {
      const input = ProvisionRemoteInput(enabled: true);
      const config = RemoteAccessConfig(token: 'secret');
      const success = ProvisionRemoteSuccess(
        config: config,
        tokenGenerated: true,
      );
      final error = NotFound('boom');

      expect(input, const ProvisionRemoteInput(enabled: true));
      expect(
        input.hashCode,
        const ProvisionRemoteInput(enabled: true).hashCode,
      );
      expect(input, isNot(const ProvisionRemoteInput(enabled: false)));
      expect(
        success,
        const ProvisionRemoteSuccess(config: config, tokenGenerated: true),
      );
      expect(
        success,
        isNot(
          const ProvisionRemoteSuccess(config: config, tokenGenerated: false),
        ),
      );
      expect(ProvisionRemoteFailed(error), ProvisionRemoteFailed(error));
      expect(
        ProvisionRemoteFailed(error).hashCode,
        ProvisionRemoteFailed(error).hashCode,
      );
    });
  });
}
