import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/filesystem/i_directory_browser.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';
import 'package:dry_devil/modules/settings/repositories/i_settings_repository.dart';
import 'package:dry_devil/modules/settings/repositories/query/read_settings_query.dart';
import 'package:dry_devil/modules/settings/repositories/query/save_settings_command.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/settings_service.dart';

final class _FakeSettingsRepository implements ISettingsRepository {
  Result<AppSettings> readResult = const Success(AppSettings.defaults);
  Result<bool> saveResult = const Success(true);

  int readCalls = 0;
  int saveCalls = 0;
  SaveSettingsCommand? savedCommand;

  @override
  Future<Result<AppSettings>> read(ReadSettingsQuery query) async {
    readCalls++;
    return readResult;
  }

  @override
  Future<Result<bool>> save(SaveSettingsCommand command) async {
    saveCalls++;
    savedCommand = command;
    return saveResult;
  }
}

final class _FakeDirectoryBrowser implements IDirectoryBrowser {
  Result<List<DirectoryEntry>> listResult = const Success(<DirectoryEntry>[]);
  Result<bool> writableResult = const Success(true);

  int listCalls = 0;
  int writableCalls = 0;
  int parentCalls = 0;
  String? lastListPath;
  String? lastWritablePath;
  String? lastParentPath;
  String parentResult = '/';

  @override
  Future<Result<List<DirectoryEntry>>> list(String path) async {
    listCalls++;
    lastListPath = path;
    return listResult;
  }

  @override
  Future<Result<bool>> isWritable(String path) async {
    writableCalls++;
    lastWritablePath = path;
    return writableResult;
  }

  @override
  String parentOf(String path) {
    parentCalls++;
    lastParentPath = path;
    return parentResult;
  }
}

SettingsService _service({
  _FakeSettingsRepository? repository,
  _FakeDirectoryBrowser? browser,
}) {
  return SettingsService(
    repository: repository ?? _FakeSettingsRepository(),
    directoryBrowser: browser ?? _FakeDirectoryBrowser(),
  );
}

void main() {
  group('SettingsService.load', () {
    test('returns the persisted settings', () async {
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        debugHttpPort: 8080,
      );
      final repository = _FakeSettingsRepository()
        ..readResult = const Success(settings);
      final service = _service(repository: repository);

      final output = await service.load(LoadSettingsInput());

      expect(output, isA<LoadSettingsSuccess>());
      expect((output as LoadSettingsSuccess).settings, settings);
      expect(repository.readCalls, 1);
    });

    test('propagates a repository failure', () async {
      const error = NotFound('settings_read_failed');
      final repository = _FakeSettingsRepository()
        ..readResult = const Failure(error);
      final service = _service(repository: repository);

      final output = await service.load(const LoadSettingsInput());

      expect(output, isA<LoadSettingsFailed>());
      expect((output as LoadSettingsFailed).error, same(error));
      expect(repository.readCalls, 1);
    });
  });

  group('SettingsService.save', () {
    test('persists settings without a log directory', () async {
      const settings = AppSettings(
        logLevel: AppLogLevel.warning,
        debugHttpPort: 8080,
      );
      final repository = _FakeSettingsRepository();
      final browser = _FakeDirectoryBrowser();
      final service = _service(repository: repository, browser: browser);

      final output = await service.save(SaveSettingsInput(settings));

      expect(output, isA<SaveSettingsSuccess>());
      final success = output as SaveSettingsSuccess;
      expect(success.settings, settings);
      expect(success.persisted, isTrue);
      expect(repository.saveCalls, 1);
      expect(repository.savedCommand?.settings, settings);
      expect(browser.listCalls, 0);
      expect(browser.writableCalls, 0);
    });

    test('validates and keeps a writable log directory', () async {
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        debugHttpPort: 8080,
      );
      final repository = _FakeSettingsRepository();
      final browser = _FakeDirectoryBrowser();
      final service = _service(repository: repository, browser: browser);

      final output = await service.save(const SaveSettingsInput(settings));

      expect(output, isA<SaveSettingsSuccess>());
      expect(
        (output as SaveSettingsSuccess).settings.logDirectory,
        '/var/log/dry_devil',
      );
      expect(repository.saveCalls, 1);
      expect(
        repository.savedCommand?.settings.logDirectory,
        '/var/log/dry_devil',
      );
      expect(browser.listCalls, 1);
      expect(browser.lastListPath, '/var/log/dry_devil');
      expect(browser.writableCalls, 1);
      expect(browser.lastWritablePath, '/var/log/dry_devil');
    });

    test('rejects invalid ports before touching dependencies', () async {
      for (final port in <int>[0, 65536, -1]) {
        final repository = _FakeSettingsRepository();
        final browser = _FakeDirectoryBrowser();
        final service = _service(repository: repository, browser: browser);

        final output = await service.save(
          SaveSettingsInput(AppSettings(debugHttpPort: port)),
        );

        expect(output, isA<SaveSettingsFailed>());
        final error = (output as SaveSettingsFailed).error;
        expect(error, isA<InvalidOperation>());
        expect(error.code, 'invalid_debug_port');
        expect(repository.readCalls, 0);
        expect(repository.saveCalls, 0);
        expect(browser.listCalls, 0);
        expect(browser.writableCalls, 0);
      }
    });

    test('rejects invalid remote ports before touching dependencies', () async {
      final invalid = <AppSettings>[
        const AppSettings(remoteHttpPort: 0),
        const AppSettings(remoteHttpPort: 65536),
        const AppSettings(remoteHttpPort: -1),
        const AppSettings(remoteHttpsPort: 0),
        const AppSettings(remoteHttpsPort: 65536),
        const AppSettings(remoteHttpsPort: -1),
      ];

      for (final settings in invalid) {
        final repository = _FakeSettingsRepository();
        final browser = _FakeDirectoryBrowser();
        final service = _service(repository: repository, browser: browser);

        final output = await service.save(SaveSettingsInput(settings));

        expect(output, isA<SaveSettingsFailed>());
        final error = (output as SaveSettingsFailed).error;
        expect(error, isA<InvalidOperation>());
        expect(
          error.code,
          settings.remoteHttpPort < 1 || settings.remoteHttpPort > 65535
              ? 'invalid_remote_http_port'
              : 'invalid_remote_https_port',
        );
        expect(repository.saveCalls, 0);
        expect(browser.listCalls, 0);
        expect(browser.writableCalls, 0);
      }
    });

    test('rejects equal remote HTTP and HTTPS ports', () async {
      final repository = _FakeSettingsRepository();
      final browser = _FakeDirectoryBrowser();
      final service = _service(repository: repository, browser: browser);

      final output = await service.save(
        const SaveSettingsInput(
          AppSettings(remoteHttpPort: 9000, remoteHttpsPort: 9000),
        ),
      );

      expect(output, isA<SaveSettingsFailed>());
      final error = (output as SaveSettingsFailed).error;
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'remote_ports_must_differ');
      expect(repository.saveCalls, 0);
      expect(browser.listCalls, 0);
    });

    test('persists distinct valid remote ports', () async {
      const settings = AppSettings(remoteHttpPort: 9000, remoteHttpsPort: 9001);
      final repository = _FakeSettingsRepository();
      final service = _service(repository: repository);

      final output = await service.save(const SaveSettingsInput(settings));

      expect(output, isA<SaveSettingsSuccess>());
      expect((output as SaveSettingsSuccess).settings, settings);
      expect(repository.saveCalls, 1);
    });

    test('propagates a directory listing failure', () async {
      const error = NotFound('directory_not_found');
      const settings = AppSettings(
        logDirectory: '/missing',
        debugHttpPort: 8080,
      );
      final repository = _FakeSettingsRepository();
      final browser = _FakeDirectoryBrowser()
        ..listResult = const Failure(error);
      final service = _service(repository: repository, browser: browser);

      final output = await service.save(const SaveSettingsInput(settings));

      expect(output, isA<SaveSettingsFailed>());
      expect((output as SaveSettingsFailed).error, same(error));
      expect(repository.saveCalls, 0);
      expect(browser.listCalls, 1);
      expect(browser.writableCalls, 0);
    });

    test('rejects a non-writable log directory', () async {
      const settings = AppSettings(
        logDirectory: '/read-only',
        debugHttpPort: 8080,
      );
      final repository = _FakeSettingsRepository();
      final browser = _FakeDirectoryBrowser()
        ..writableResult = const Success(false);
      final service = _service(repository: repository, browser: browser);

      final output = await service.save(const SaveSettingsInput(settings));

      expect(output, isA<SaveSettingsFailed>());
      final error = (output as SaveSettingsFailed).error;
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'log_directory_not_writable');
      expect(repository.saveCalls, 0);
      expect(browser.writableCalls, 1);
    });

    test('propagates a writability probe failure', () async {
      const error = CouldNotExecute('directory_probe_failed');
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        debugHttpPort: 8080,
      );
      final repository = _FakeSettingsRepository();
      final browser = _FakeDirectoryBrowser()
        ..writableResult = const Failure(error);
      final service = _service(repository: repository, browser: browser);

      final output = await service.save(const SaveSettingsInput(settings));

      expect(output, isA<SaveSettingsFailed>());
      expect((output as SaveSettingsFailed).error, same(error));
      expect(repository.saveCalls, 0);
      expect(browser.writableCalls, 1);
    });

    test('propagates a persistence failure', () async {
      const error = CouldNotExecute('settings_save_failed');
      const settings = AppSettings(debugHttpPort: 8080);
      final repository = _FakeSettingsRepository()
        ..saveResult = const Failure(error);
      final service = _service(repository: repository);

      final output = await service.save(const SaveSettingsInput(settings));

      expect(output, isA<SaveSettingsFailed>());
      expect((output as SaveSettingsFailed).error, same(error));
      expect(repository.saveCalls, 1);
    });
  });

  group('SettingsService.listDirectories', () {
    test('returns the requested path and the listed entries', () async {
      const entries = [
        DirectoryEntry(name: 'dry_devil', path: '/var/log/dry_devil'),
        DirectoryEntry(name: 'nginx', path: '/var/log/nginx'),
      ];
      final browser = _FakeDirectoryBrowser()
        ..listResult = const Success(entries);
      final service = _service(browser: browser);

      final output = await service.listDirectories(
        const ListDirectoriesInput('/var/log'),
      );

      expect(output, isA<ListDirectoriesSuccess>());
      final success = output as ListDirectoriesSuccess;
      expect(success.path, '/var/log');
      expect(success.directories, entries);
      expect(browser.listCalls, 1);
      expect(browser.lastListPath, '/var/log');
    });

    test('propagates a listing failure', () async {
      const error = InvalidOperation('not_a_directory');
      final browser = _FakeDirectoryBrowser()
        ..listResult = const Failure(error);
      final service = _service(browser: browser);

      final output = await service.listDirectories(
        const ListDirectoriesInput('/etc/hosts'),
      );

      expect(output, isA<ListDirectoriesFailed>());
      expect((output as ListDirectoriesFailed).error, same(error));
      expect(browser.listCalls, 1);
    });
  });

  group('SettingsService.checkWritable', () {
    test('returns both writable and non-writable results', () async {
      for (final writable in <bool>[true, false]) {
        final browser = _FakeDirectoryBrowser()
          ..writableResult = Success(writable);
        final service = _service(browser: browser);

        final output = await service.checkWritable(
          const CheckWritableInput('/var/log'),
        );

        expect(output, isA<CheckWritableSuccess>());
        expect((output as CheckWritableSuccess).writable, writable);
        expect(browser.writableCalls, 1);
        expect(browser.lastWritablePath, '/var/log');
      }
    });

    test('propagates a probe failure', () async {
      const error = CouldNotExecute('directory_probe_failed');
      final browser = _FakeDirectoryBrowser()
        ..writableResult = const Failure(error);
      final service = _service(browser: browser);

      final output = await service.checkWritable(
        const CheckWritableInput('/var/log'),
      );

      expect(output, isA<CheckWritableFailed>());
      expect((output as CheckWritableFailed).error, same(error));
      expect(browser.writableCalls, 1);
    });
  });

  group('SettingsService.parentOf', () {
    test('delegates to the directory browser', () {
      final browser = _FakeDirectoryBrowser()..parentResult = '/var/log';
      final service = _service(browser: browser);

      final parent = service.parentOf('/var/log/dry_devil');

      expect(parent, '/var/log');
      expect(browser.parentCalls, 1);
      expect(browser.lastParentPath, '/var/log/dry_devil');
    });
  });

  group('Settings service I/O value objects', () {
    test('are equatable', () {
      const settings = AppSettings(
        logDirectory: '/var/log/dry_devil',
        debugHttpPort: 8080,
      );
      const entries = [
        DirectoryEntry(name: 'dry_devil', path: '/var/log/dry_devil'),
      ];
      final error = NotFound('boom');

      expect(const LoadSettingsInput(), const LoadSettingsInput());
      expect(
        const LoadSettingsInput().hashCode,
        const LoadSettingsInput().hashCode,
      );
      expect(
        const LoadSettingsSuccess(settings),
        const LoadSettingsSuccess(settings),
      );
      expect(
        const LoadSettingsSuccess(settings).hashCode,
        const LoadSettingsSuccess(settings).hashCode,
      );
      expect(LoadSettingsFailed(error), LoadSettingsFailed(error));
      expect(
        LoadSettingsFailed(error).hashCode,
        LoadSettingsFailed(error).hashCode,
      );

      expect(
        const SaveSettingsInput(settings),
        const SaveSettingsInput(settings),
      );
      expect(
        const SaveSettingsInput(settings).hashCode,
        const SaveSettingsInput(settings).hashCode,
      );
      expect(
        const SaveSettingsSuccess(settings: settings, persisted: true),
        const SaveSettingsSuccess(settings: settings, persisted: true),
      );
      expect(
        const SaveSettingsSuccess(settings: settings, persisted: true).hashCode,
        const SaveSettingsSuccess(settings: settings, persisted: true).hashCode,
      );
      expect(SaveSettingsFailed(error), SaveSettingsFailed(error));
      expect(
        SaveSettingsFailed(error).hashCode,
        SaveSettingsFailed(error).hashCode,
      );

      expect(
        const ListDirectoriesInput('/var/log'),
        const ListDirectoriesInput('/var/log'),
      );
      expect(
        const ListDirectoriesInput('/var/log').hashCode,
        const ListDirectoriesInput('/var/log').hashCode,
      );
      expect(
        const ListDirectoriesSuccess(path: '/var/log', directories: entries),
        const ListDirectoriesSuccess(path: '/var/log', directories: entries),
      );
      expect(
        const ListDirectoriesSuccess(
          path: '/var/log',
          directories: entries,
        ).hashCode,
        const ListDirectoriesSuccess(
          path: '/var/log',
          directories: entries,
        ).hashCode,
      );
      expect(ListDirectoriesFailed(error), ListDirectoriesFailed(error));
      expect(
        ListDirectoriesFailed(error).hashCode,
        ListDirectoriesFailed(error).hashCode,
      );

      expect(
        const CheckWritableInput('/var/log'),
        const CheckWritableInput('/var/log'),
      );
      expect(
        const CheckWritableInput('/var/log').hashCode,
        const CheckWritableInput('/var/log').hashCode,
      );
      expect(
        const CheckWritableSuccess(true),
        const CheckWritableSuccess(true),
      );
      expect(
        const CheckWritableSuccess(true).hashCode,
        const CheckWritableSuccess(true).hashCode,
      );
      expect(CheckWritableFailed(error), CheckWritableFailed(error));
      expect(
        CheckWritableFailed(error).hashCode,
        CheckWritableFailed(error).hashCode,
      );

      expect(
        const LoadSettingsSuccess(settings),
        isNot(const LoadSettingsSuccess(AppSettings.defaults)),
      );
      expect(
        const SaveSettingsSuccess(settings: settings, persisted: true),
        isNot(const SaveSettingsSuccess(settings: settings, persisted: false)),
      );
      expect(
        const ListDirectoriesSuccess(path: '/var/log', directories: entries),
        isNot(const ListDirectoriesSuccess(path: '/tmp', directories: entries)),
      );
      expect(
        const CheckWritableSuccess(true),
        isNot(const CheckWritableSuccess(false)),
      );
    });
  });
}
