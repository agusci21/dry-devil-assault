import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/repositories/query/read_settings_query.dart';
import 'package:dry_devil/modules/settings/repositories/query/save_settings_command.dart';
import 'package:dry_devil/modules/settings/repositories/settings_repository.dart';

final class _FakeStore implements ISettingsStore {
  _FakeStore([this.values]);

  Map<String, Object?>? values;
  Object? readError;
  Object? writeError;
  int writeCalls = 0;
  Map<String, Object?>? written;

  @override
  Future<Map<String, Object?>?> read() async {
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
  group('SettingsRepository.read', () {
    test('returns defaults when the store has no document', () async {
      final repository = SettingsRepository(store: _FakeStore());

      final result = await repository.read(const ReadSettingsQuery());

      expect(result, isA<Success<AppSettings>>());
      expect(result.valueOrNull, AppSettings.defaults);
    });

    test('parses the stored document', () async {
      final store = _FakeStore({
        'logDirectory': ' /var/log/dry_devil ',
        'logLevel': 'debug',
        'debugHttpEnabled': true,
        'debugHttpPort': 8080,
      });
      final repository = SettingsRepository(store: store);

      final result = await repository.read(const ReadSettingsQuery());

      expect(
        result.valueOrNull,
        const AppSettings(
          logDirectory: '/var/log/dry_devil',
          logLevel: AppLogLevel.debug,
          debugHttpEnabled: true,
          debugHttpPort: 8080,
        ),
      );
    });

    test('maps a store failure to CouldNotExecute and logs', () async {
      final store = _FakeStore()..readError = StateError('box broken');
      final logger = _FakeLogger();
      final repository = SettingsRepository(store: store, logger: logger);

      final result = await repository.read(const ReadSettingsQuery());

      expect(result, isA<Failure<AppSettings>>());
      expect(result.errorOrNull?.code, 'settings_read_failed');
      expect(result.errorOrNull?.message, contains('box broken'));
      expect(logger.events, ['settings.read_failed']);
      expect(logger.levels, [AppLogLevel.error]);
      expect(logger.messages.single, contains('box broken'));
      expect(logger.payloads.single, {'code': 'settings_read_failed'});
    });
  });

  group('SettingsRepository.save', () {
    test('persists the settings map', () async {
      final store = _FakeStore();
      final repository = SettingsRepository(store: store);
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        logLevel: AppLogLevel.warning,
        debugHttpEnabled: true,
        debugHttpPort: 8080,
      );

      final result = await repository.save(const SaveSettingsCommand(settings));

      expect(result, isA<Success<bool>>());
      expect(result.valueOrNull, isTrue);
      expect(store.writeCalls, 1);
      expect(store.written, settings.toMap());
    });

    test('maps a store failure to CouldNotExecute and logs', () async {
      final store = _FakeStore()..writeError = StateError('disk full');
      final logger = _FakeLogger();
      final repository = SettingsRepository(store: store, logger: logger);

      final result = await repository.save(
        const SaveSettingsCommand(AppSettings.defaults),
      );

      expect(result, isA<Failure<bool>>());
      expect(result.errorOrNull?.code, 'settings_save_failed');
      expect(result.errorOrNull?.message, contains('disk full'));
      expect(logger.events, ['settings.save_failed']);
      expect(logger.levels, [AppLogLevel.error]);
      expect(logger.messages.single, contains('disk full'));
      expect(logger.payloads.single, {'code': 'settings_save_failed'});
    });
  });

  group('Settings queries', () {
    test('are equatable value objects', () {
      // Non-const invocation: forces Equatable to compare props instead of
      // short-circuiting on identical const instances.
      expect(ReadSettingsQuery(), const ReadSettingsQuery());
      expect(ReadSettingsQuery().hashCode, const ReadSettingsQuery().hashCode);
      expect(
        const SaveSettingsCommand(AppSettings.defaults),
        const SaveSettingsCommand(AppSettings.defaults),
      );
      expect(
        const SaveSettingsCommand(AppSettings.defaults).hashCode,
        const SaveSettingsCommand(AppSettings.defaults).hashCode,
      );
    });
  });
}
