import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/security/i_token_generator.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/i_remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/read_remote_access_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/save_remote_access_command.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/remote_access_service.dart';

final class _FakeRepository implements IRemoteAccessRepository {
  Result<RemoteAccessConfig> readResult = const Success(RemoteAccessConfig());
  Result<bool> saveResult = const Success(true);

  int readCalls = 0;
  int saveCalls = 0;
  SaveRemoteAccessCommand? savedCommand;

  @override
  Future<Result<RemoteAccessConfig>> read(ReadRemoteAccessQuery query) async {
    readCalls++;
    return readResult;
  }

  @override
  Future<Result<bool>> save(SaveRemoteAccessCommand command) async {
    saveCalls++;
    savedCommand = command;
    return saveResult;
  }
}

final class _FakeTokenGenerator implements ITokenGenerator {
  _FakeTokenGenerator([this.token = 'generated-token']);

  final String token;
  int calls = 0;

  @override
  String generate() {
    calls++;
    return token;
  }
}

RemoteAccessService _service({
  _FakeRepository? repository,
  _FakeTokenGenerator? generator,
}) {
  return RemoteAccessService(
    repository: repository ?? _FakeRepository(),
    tokenGenerator: generator ?? _FakeTokenGenerator(),
  );
}

void main() {
  group('RemoteAccessService.read', () {
    test('returns the persisted configuration', () async {
      const config = RemoteAccessConfig(
        enabled: true,
        token: 'secret',
        httpPort: 9000,
        httpsPort: 9001,
      );
      final repository = _FakeRepository()..readResult = const Success(config);
      final service = _service(repository: repository);

      final output = await service.read(const ReadRemoteAccessInput());

      expect(output, isA<ReadRemoteAccessSuccess>());
      expect((output as ReadRemoteAccessSuccess).config, config);
      expect(repository.readCalls, 1);
    });

    test('propagates a repository failure', () async {
      const error = NotFound('remote_access_read_failed');
      final repository = _FakeRepository()..readResult = const Failure(error);
      final service = _service(repository: repository);

      final output = await service.read(const ReadRemoteAccessInput());

      expect(output, isA<ReadRemoteAccessFailed>());
      expect((output as ReadRemoteAccessFailed).error, same(error));
    });
  });

  group('RemoteAccessService.set', () {
    test('persists a valid configuration', () async {
      const config = RemoteAccessConfig(
        enabled: true,
        httpsEnabled: true,
        authEnabled: false,
        token: 'secret',
        httpPort: 9000,
        httpsPort: 9001,
      );
      final repository = _FakeRepository();
      final service = _service(repository: repository);

      final output = await service.set(const SetRemoteAccessInput(config));

      expect(output, isA<SetRemoteAccessSuccess>());
      final success = output as SetRemoteAccessSuccess;
      expect(success.config, config);
      expect(success.persisted, isTrue);
      expect(repository.saveCalls, 1);
      expect(repository.savedCommand?.config, config);
    });

    test('rejects invalid HTTP and HTTPS ports', () async {
      final invalid = <(RemoteAccessConfig, String)>[
        (const RemoteAccessConfig(httpPort: 0), 'invalid_remote_http_port'),
        (const RemoteAccessConfig(httpPort: 65536), 'invalid_remote_http_port'),
        (const RemoteAccessConfig(httpsPort: 0), 'invalid_remote_https_port'),
        (
          const RemoteAccessConfig(httpsPort: 65536),
          'invalid_remote_https_port',
        ),
        (
          const RemoteAccessConfig(httpPort: 9000, httpsPort: 9000),
          'remote_ports_must_differ',
        ),
      ];

      for (final (config, code) in invalid) {
        final repository = _FakeRepository();
        final service = _service(repository: repository);

        final output = await service.set(SetRemoteAccessInput(config));

        expect(output, isA<SetRemoteAccessFailed>());
        final error = (output as SetRemoteAccessFailed).error;
        expect(error, isA<InvalidOperation>());
        expect(error.code, code);
        expect(repository.saveCalls, 0);
      }
    });

    test('propagates a persistence failure', () async {
      const error = CouldNotExecute('remote_access_save_failed');
      final repository = _FakeRepository()..saveResult = const Failure(error);
      final service = _service(repository: repository);

      final output = await service.set(
        const SetRemoteAccessInput(RemoteAccessConfig()),
      );

      expect(output, isA<SetRemoteAccessFailed>());
      expect((output as SetRemoteAccessFailed).error, same(error));
      expect(repository.saveCalls, 1);
    });
  });

  group('RemoteAccessService.regenerateToken', () {
    test('generates and persists a new token', () async {
      const current = RemoteAccessConfig(
        enabled: true,
        token: 'old-token',
        httpPort: 9000,
        httpsPort: 9001,
      );
      final repository = _FakeRepository()..readResult = const Success(current);
      final generator = _FakeTokenGenerator('new-token');
      final service = _service(repository: repository, generator: generator);

      final output = await service.regenerateToken(
        const RegenerateTokenInput(),
      );

      expect(output, isA<RegenerateTokenSuccess>());
      final config = (output as RegenerateTokenSuccess).config;
      expect(config.token, 'new-token');
      expect(config.enabled, isTrue);
      expect(config.httpPort, 9000);
      expect(config.httpsPort, 9001);
      expect(generator.calls, 1);
      expect(repository.readCalls, 1);
      expect(repository.saveCalls, 1);
      expect(repository.savedCommand?.config, config);
    });

    test('propagates a read failure without generating', () async {
      const error = NotFound('remote_access_read_failed');
      final repository = _FakeRepository()..readResult = const Failure(error);
      final generator = _FakeTokenGenerator();
      final service = _service(repository: repository, generator: generator);

      final output = await service.regenerateToken(
        const RegenerateTokenInput(),
      );

      expect(output, isA<RegenerateTokenFailed>());
      expect((output as RegenerateTokenFailed).error, same(error));
      expect(generator.calls, 0);
      expect(repository.saveCalls, 0);
    });

    test('propagates a save failure', () async {
      const error = CouldNotExecute('remote_access_save_failed');
      final repository = _FakeRepository()..saveResult = const Failure(error);
      final generator = _FakeTokenGenerator();
      final service = _service(repository: repository, generator: generator);

      final output = await service.regenerateToken(
        const RegenerateTokenInput(),
      );

      expect(output, isA<RegenerateTokenFailed>());
      expect((output as RegenerateTokenFailed).error, same(error));
      expect(generator.calls, 1);
      expect(repository.saveCalls, 1);
    });
  });

  group('Remote access service I/O value objects', () {
    test('are equatable', () {
      const config = RemoteAccessConfig(token: 'secret');
      final error = NotFound('boom');

      expect(const ReadRemoteAccessInput(), const ReadRemoteAccessInput());
      expect(
        const ReadRemoteAccessInput().hashCode,
        const ReadRemoteAccessInput().hashCode,
      );
      expect(
        const ReadRemoteAccessSuccess(config),
        const ReadRemoteAccessSuccess(config),
      );
      expect(
        const ReadRemoteAccessSuccess(config).hashCode,
        const ReadRemoteAccessSuccess(config).hashCode,
      );
      expect(ReadRemoteAccessFailed(error), ReadRemoteAccessFailed(error));
      expect(
        ReadRemoteAccessFailed(error).hashCode,
        ReadRemoteAccessFailed(error).hashCode,
      );
      expect(
        const ReadRemoteAccessSuccess(config),
        isNot(const ReadRemoteAccessSuccess(RemoteAccessConfig())),
      );

      expect(
        const SetRemoteAccessInput(config),
        const SetRemoteAccessInput(config),
      );
      expect(
        const SetRemoteAccessInput(config).hashCode,
        const SetRemoteAccessInput(config).hashCode,
      );
      expect(
        const SetRemoteAccessSuccess(config: config, persisted: true),
        const SetRemoteAccessSuccess(config: config, persisted: true),
      );
      expect(
        const SetRemoteAccessSuccess(config: config, persisted: true).hashCode,
        const SetRemoteAccessSuccess(config: config, persisted: true).hashCode,
      );
      expect(
        const SetRemoteAccessSuccess(config: config, persisted: true),
        isNot(const SetRemoteAccessSuccess(config: config, persisted: false)),
      );
      expect(SetRemoteAccessFailed(error), SetRemoteAccessFailed(error));
      expect(
        SetRemoteAccessFailed(error).hashCode,
        SetRemoteAccessFailed(error).hashCode,
      );

      expect(const RegenerateTokenInput(), const RegenerateTokenInput());
      expect(
        const RegenerateTokenInput().hashCode,
        const RegenerateTokenInput().hashCode,
      );
      expect(
        const RegenerateTokenSuccess(config),
        const RegenerateTokenSuccess(config),
      );
      expect(
        const RegenerateTokenSuccess(config).hashCode,
        const RegenerateTokenSuccess(config).hashCode,
      );
      expect(
        const RegenerateTokenSuccess(config),
        isNot(const RegenerateTokenSuccess(RemoteAccessConfig())),
      );
      expect(RegenerateTokenFailed(error), RegenerateTokenFailed(error));
      expect(
        RegenerateTokenFailed(error).hashCode,
        RegenerateTokenFailed(error).hashCode,
      );
    });
  });
}
