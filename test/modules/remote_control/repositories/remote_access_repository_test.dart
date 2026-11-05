import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/read_remote_access_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/save_remote_access_command.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/remote_access_repository.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

final class _FakeStore implements ISettingsStore {
  _FakeStore([this.values]);

  Map<String, Object?>? values;
  Object? readError;
  Object? writeError;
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
  }
}

final class _FakeLogger extends IAppLogger {
  final List<AppLogLevel> levels = [];
  final List<String> events = [];
  final List<String> messages = [];
  final List<Map<String, Object?>> payloads = [];

  @override
  AppLogLevel get minLevel => AppLogLevel.debug;

  @override
  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) {
    levels.add(level);
    events.add(event);
    messages.add(message);
    payloads.add(data);
  }

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}
}

void main() {
  group('RemoteAccessRepository.read', () {
    test('returns defaults when the store has no document', () async {
      final repository = RemoteAccessRepository(store: _FakeStore());

      final result = await repository.read(const ReadRemoteAccessQuery());

      expect(result, isA<Success<RemoteAccessConfig>>());
      expect(result.valueOrNull, const RemoteAccessConfig());
    });

    test('projects the stored settings document', () async {
      final store = _FakeStore({
        'logDirectory': '/var/log/dry_devil',
        'remoteApiEnabled': true,
        'remoteHttpsEnabled': true,
        'remoteAuthEnabled': false,
        'remoteApiToken': 'stored-token',
        'remoteHttpPort': 9000,
        'remoteHttpsPort': 9001,
      });
      final repository = RemoteAccessRepository(store: store);

      final result = await repository.read(const ReadRemoteAccessQuery());

      expect(
        result.valueOrNull,
        const RemoteAccessConfig(
          enabled: true,
          httpsEnabled: true,
          authEnabled: false,
          token: 'stored-token',
          httpPort: 9000,
          httpsPort: 9001,
        ),
      );
      expect(store.readCalls, 1);
    });

    test('maps a store failure to CouldNotExecute and logs', () async {
      final store = _FakeStore()..readError = StateError('box broken');
      final logger = _FakeLogger();
      final repository = RemoteAccessRepository(store: store, logger: logger);

      final result = await repository.read(const ReadRemoteAccessQuery());

      expect(result, isA<Failure<RemoteAccessConfig>>());
      expect(result.errorOrNull?.code, 'remote_access_read_failed');
      expect(result.errorOrNull?.message, contains('box broken'));
      expect(logger.events, ['remote_access.read_failed']);
      expect(logger.levels, [AppLogLevel.error]);
      expect(logger.payloads.single, {'code': 'remote_access_read_failed'});
    });
  });

  group('RemoteAccessRepository.save', () {
    test('preserves unrelated settings when writing', () async {
      final store = _FakeStore({
        'logDirectory': '/var/log/dry_devil',
        'logLevel': 'debug',
        'debugHttpPort': 8080,
      });
      final repository = RemoteAccessRepository(store: store);
      const config = RemoteAccessConfig(
        enabled: true,
        httpsEnabled: true,
        authEnabled: false,
        token: 'new-token',
        httpPort: 9000,
        httpsPort: 9001,
      );

      final result = await repository.save(
        const SaveRemoteAccessCommand(config),
      );

      expect(result, isA<Success<bool>>());
      expect(result.valueOrNull, isTrue);
      expect(store.writeCalls, 1);
      final expected = config.applyTo(AppSettings.fromMap(store.values));
      expect(store.written, expected.toMap());
      expect(store.written?['logDirectory'], '/var/log/dry_devil');
      expect(store.written?['logLevel'], 'debug');
      expect(store.written?['debugHttpPort'], 8080);
    });

    test('writes defaults plus the config when nothing was stored', () async {
      final store = _FakeStore();
      final repository = RemoteAccessRepository(store: store);
      const config = RemoteAccessConfig(token: 'token');

      final result = await repository.save(
        const SaveRemoteAccessCommand(config),
      );

      expect(result.valueOrNull, isTrue);
      expect(store.written, config.applyTo(AppSettings.defaults).toMap());
    });

    test('maps a store failure to CouldNotExecute and logs', () async {
      final store = _FakeStore()..writeError = StateError('disk full');
      final logger = _FakeLogger();
      final repository = RemoteAccessRepository(store: store, logger: logger);

      final result = await repository.save(
        const SaveRemoteAccessCommand(RemoteAccessConfig()),
      );

      expect(result, isA<Failure<bool>>());
      expect(result.errorOrNull?.code, 'remote_access_save_failed');
      expect(result.errorOrNull?.message, contains('disk full'));
      expect(logger.events, ['remote_access.save_failed']);
      expect(logger.levels, [AppLogLevel.error]);
      expect(logger.payloads.single, {'code': 'remote_access_save_failed'});
    });
  });

  group('Remote access repository value objects', () {
    test('are equatable', () {
      expect(ReadRemoteAccessQuery(), const ReadRemoteAccessQuery());
      expect(
        ReadRemoteAccessQuery().hashCode,
        const ReadRemoteAccessQuery().hashCode,
      );
      expect(
        const SaveRemoteAccessCommand(RemoteAccessConfig(token: 'a')),
        const SaveRemoteAccessCommand(RemoteAccessConfig(token: 'a')),
      );
      expect(
        const SaveRemoteAccessCommand(RemoteAccessConfig(token: 'a')).hashCode,
        const SaveRemoteAccessCommand(RemoteAccessConfig(token: 'a')).hashCode,
      );
      expect(
        const SaveRemoteAccessCommand(RemoteAccessConfig(token: 'a')),
        isNot(const SaveRemoteAccessCommand(RemoteAccessConfig(token: 'b'))),
      );
    });
  });
}
