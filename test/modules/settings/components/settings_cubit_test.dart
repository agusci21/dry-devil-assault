import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_cubit.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_state.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_output.dart';

import '../../../test_helpers.dart';

final class _FakeSettingsService implements ISettingsService {
  LoadSettingsOutput loadResult = const LoadSettingsSuccess(
    AppSettings.defaults,
  );
  List<DirectoryEntry> directories = const <DirectoryEntry>[];
  AppError? listError;
  Completer<void>? listGate;
  String? gatedListPath;
  bool writable = true;
  AppError? writableError;
  SaveSettingsOutput? saveResult;
  AppError? saveError;
  String parentResult = '/';

  int loadCalls = 0;
  int saveCalls = 0;
  int parentCalls = 0;
  String? lastListPath;
  String? lastWritablePath;
  String? lastParentPath;
  final List<String> listedPaths = <String>[];

  @override
  Future<LoadSettingsOutput> load(LoadSettingsInput input) async {
    loadCalls++;
    return loadResult;
  }

  @override
  Future<ListDirectoriesOutput> listDirectories(
    ListDirectoriesInput input,
  ) async {
    listedPaths.add(input.path);
    lastListPath = input.path;
    final gate = listGate;
    if (gate != null &&
        (gatedListPath == null || gatedListPath == input.path)) {
      await gate.future;
    }
    final error = listError;
    if (error != null) return ListDirectoriesFailed(error);
    return ListDirectoriesSuccess(path: input.path, directories: directories);
  }

  @override
  Future<CheckWritableOutput> checkWritable(CheckWritableInput input) async {
    lastWritablePath = input.path;
    final error = writableError;
    if (error != null) return CheckWritableFailed(error);
    return CheckWritableSuccess(writable);
  }

  @override
  Future<SaveSettingsOutput> save(SaveSettingsInput input) async {
    saveCalls++;
    final result = saveResult;
    if (result != null) return result;
    final error = saveError;
    if (error != null) return SaveSettingsFailed(error);
    return SaveSettingsSuccess(settings: input.settings, persisted: true);
  }

  @override
  String parentOf(String path) {
    parentCalls++;
    lastParentPath = path;
    return parentResult;
  }
}

SettingsCubit _cubit(ISettingsService service, {FakeAppLifecycle? lifecycle}) {
  final cubit = SettingsCubit(
    service: service,
    lifecycle: lifecycle ?? FakeAppLifecycle(),
  );
  addTearDown(cubit.close);
  return cubit;
}

void main() {
  test('starts with defaults, the default directory and loading', () {
    const state = SettingsState();

    expect(state.settings, AppSettings.defaults);
    expect(state.browsePath, AppConstants.defaultLogDirectory);
    expect(state.directories, isEmpty);
    expect(state.isLoading, isTrue);
    expect(state.isBrowsing, isFalse);
    expect(state.isSaving, isFalse);
    expect(state.saved, isFalse);
    expect(state.writable, isFalse);
    expect(state.error, isNull);
    expect(state.configuredLogDirectory, AppConstants.defaultLogDirectory);
  });

  group('SettingsCubit.load', () {
    test('browses the default log directory when none is persisted', () async {
      final service = _FakeSettingsService();
      final cubit = _cubit(service);

      await cubit.load();

      expect(service.loadCalls, 1);
      expect(service.listedPaths, [AppConstants.defaultLogDirectory]);
      expect(service.lastWritablePath, AppConstants.defaultLogDirectory);
      expect(cubit.state.settings, AppSettings.defaults);
      expect(cubit.state.browsePath, AppConstants.defaultLogDirectory);
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.isBrowsing, isFalse);
      expect(cubit.state.writable, isTrue);
      expect(cubit.state.error, isNull);
    });

    test('browses the persisted log directory', () async {
      const settings = AppSettings(
        logDirectory: '/tmp/logs',
        logLevel: AppLogLevel.debug,
      );
      const entries = [
        DirectoryEntry(name: 'nested', path: '/tmp/logs/nested'),
      ];
      final service = _FakeSettingsService()
        ..loadResult = const LoadSettingsSuccess(settings)
        ..directories = entries;
      final cubit = _cubit(service);

      await cubit.load();

      expect(service.listedPaths, ['/tmp/logs']);
      expect(cubit.state.settings, settings);
      expect(cubit.state.browsePath, '/tmp/logs');
      expect(cubit.state.directories, entries);
      expect(cubit.state.configuredLogDirectory, '/tmp/logs');
    });

    test('reports a load failure and browses the root', () async {
      final loadError = NotFound('load_failed');
      final browseError = CouldNotExecute('browse_failed');
      final service = _FakeSettingsService()
        ..loadResult = LoadSettingsFailed(loadError)
        ..listError = browseError
        ..listGate = Completer<void>()
        ..gatedListPath = '/';
      final cubit = _cubit(service);

      final pending = cubit.load();
      await pumpEventQueue();

      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.error, same(loadError));
      expect(cubit.state.isBrowsing, isTrue);
      expect(service.listedPaths, ['/']);

      service.listGate!.complete();
      await pending;

      expect(cubit.state.error, same(browseError));
      expect(cubit.state.isBrowsing, isFalse);
      expect(cubit.state.browsePath, AppConstants.defaultLogDirectory);
    });
  });

  group('SettingsCubit.browse', () {
    test('lists the path and keeps a writable directory', () async {
      const entries = [
        DirectoryEntry(name: 'dry_devil', path: '/var/log/dry_devil'),
        DirectoryEntry(name: 'nginx', path: '/var/log/nginx'),
      ];
      final service = _FakeSettingsService()..directories = entries;
      final cubit = _cubit(service);

      await cubit.browse('/var/log');

      expect(cubit.state.browsePath, '/var/log');
      expect(cubit.state.directories, entries);
      expect(cubit.state.writable, isTrue);
      expect(cubit.state.isBrowsing, isFalse);
      expect(cubit.state.error, isNull);
      expect(service.lastListPath, '/var/log');
      expect(service.lastWritablePath, '/var/log');
    });

    test('keeps the previous position on a listing failure', () async {
      const error = InvalidOperation('not_a_directory');
      final service = _FakeSettingsService()..listError = error;
      final cubit = _cubit(service);

      await cubit.browse('/etc/hosts');

      expect(cubit.state.error, same(error));
      expect(cubit.state.browsePath, AppConstants.defaultLogDirectory);
      expect(cubit.state.directories, isEmpty);
      expect(cubit.state.isBrowsing, isFalse);
      expect(cubit.state.writable, isFalse);
      expect(service.lastWritablePath, isNull);
    });

    test('marks a non-writable directory', () async {
      const entries = [DirectoryEntry(name: 'read-only', path: '/read-only')];
      final service = _FakeSettingsService()
        ..writable = false
        ..directories = entries;
      final cubit = _cubit(service);

      await cubit.browse('/read-only');

      expect(cubit.state.browsePath, '/read-only');
      expect(cubit.state.directories, entries);
      expect(cubit.state.writable, isFalse);
      expect(cubit.state.isBrowsing, isFalse);
      expect(cubit.state.error, isNull);
    });

    test('keeps the listing on a writability probe failure', () async {
      final error = CouldNotExecute('directory_probe_failed');
      const entries = [
        DirectoryEntry(name: 'dry_devil', path: '/var/log/dry_devil'),
      ];
      final service = _FakeSettingsService()
        ..writableError = error
        ..directories = entries;
      final cubit = _cubit(service);

      await cubit.browse('/var/log');

      expect(cubit.state.browsePath, '/var/log');
      expect(cubit.state.directories, entries);
      expect(cubit.state.writable, isFalse);
      expect(cubit.state.isBrowsing, isFalse);
      expect(cubit.state.error, same(error));
    });
  });

  test('openDirectory browses the entry path', () async {
    final service = _FakeSettingsService();
    final cubit = _cubit(service);

    await cubit.openDirectory(
      const DirectoryEntry(name: 'logs', path: '/var/log'),
    );

    expect(service.lastListPath, '/var/log');
    expect(cubit.state.browsePath, '/var/log');
  });

  test('goUp asks for the parent and handles the root', () async {
    final service = _FakeSettingsService()..parentResult = '/var';
    final cubit = _cubit(service);

    await cubit.browse('/var/log');
    await cubit.goUp();

    expect(service.lastParentPath, '/var/log');
    expect(service.lastListPath, '/var');
    expect(service.parentCalls, 1);
    expect(cubit.state.browsePath, '/var');

    await cubit.browse('/');
    service.parentResult = '/';
    await cubit.goUp();

    expect(service.lastParentPath, '/');
    expect(service.lastListPath, '/');
    expect(service.parentCalls, 2);
    expect(cubit.state.browsePath, '/');
  });

  test(
    'selectCurrentDirectory stores the picker path and clears saved',
    () async {
      final service = _FakeSettingsService();
      final cubit = _cubit(service);
      await cubit.save();
      expect(cubit.state.saved, isTrue);

      await cubit.browse('/tmp/logs');
      cubit.selectCurrentDirectory();

      expect(cubit.state.settings.logDirectory, '/tmp/logs');
      expect(cubit.state.configuredLogDirectory, '/tmp/logs');
      expect(cubit.state.saved, isFalse);
    },
  );

  test('clearLogDirectory falls back to the default', () async {
    final service = _FakeSettingsService();
    final cubit = _cubit(service);

    await cubit.browse('/tmp/logs');
    cubit.selectCurrentDirectory();
    await cubit.save();
    expect(cubit.state.saved, isTrue);

    cubit.clearLogDirectory();

    expect(cubit.state.settings.logDirectory, isNull);
    expect(
      cubit.state.configuredLogDirectory,
      AppConstants.defaultLogDirectory,
    );
    expect(cubit.state.saved, isFalse);
  });

  test('setters update the settings and clear saved', () async {
    final service = _FakeSettingsService();
    final cubit = _cubit(service);
    await cubit.save();
    expect(cubit.state.saved, isTrue);

    cubit.setLogLevel(AppLogLevel.debug);
    expect(cubit.state.settings.logLevel, AppLogLevel.debug);
    expect(cubit.state.saved, isFalse);

    await cubit.save();
    cubit.setDebugEnabled(true);
    expect(cubit.state.settings.debugHttpEnabled, isTrue);
    expect(cubit.state.saved, isFalse);

    await cubit.save();
    cubit.setDebugEnabled(false);
    expect(cubit.state.settings.debugHttpEnabled, isFalse);

    await cubit.save();
    cubit.setDebugPort(8080);
    expect(cubit.state.settings.debugHttpPort, 8080);
    expect(cubit.state.saved, isFalse);
  });

  test('setDebugPort clamps out-of-range ports', () {
    final cubit = _cubit(_FakeSettingsService());

    cubit.setDebugPort(0);
    expect(cubit.state.settings.debugHttpPort, 1);

    cubit.setDebugPort(70000);
    expect(cubit.state.settings.debugHttpPort, 65535);

    cubit.setDebugPort(1);
    expect(cubit.state.settings.debugHttpPort, 1);

    cubit.setDebugPort(65535);
    expect(cubit.state.settings.debugHttpPort, 65535);
  });

  group('SettingsCubit.save', () {
    test('persists and stores the service-normalized settings', () async {
      const normalized = AppSettings(
        logDirectory: '/var/log/dry_devil',
        debugHttpPort: 8080,
      );
      final service = _FakeSettingsService()
        ..saveResult = const SaveSettingsSuccess(
          settings: normalized,
          persisted: true,
        );
      final cubit = _cubit(service);

      await cubit.save();

      expect(service.saveCalls, 1);
      expect(cubit.state.settings, normalized);
      expect(cubit.state.isSaving, isFalse);
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.error, isNull);
    });

    test('reports a persistence failure', () async {
      const error = CouldNotExecute('settings_save_failed');
      final service = _FakeSettingsService()..saveError = error;
      final cubit = _cubit(service);

      await cubit.save();

      expect(service.saveCalls, 1);
      expect(cubit.state.isSaving, isFalse);
      expect(cubit.state.saved, isFalse);
      expect(cubit.state.error, same(error));
    });
  });

  test('restart delegates to the lifecycle', () async {
    final lifecycle = FakeAppLifecycle();
    final cubit = SettingsCubit(
      service: _FakeSettingsService(),
      lifecycle: lifecycle,
    );
    addTearDown(cubit.close);

    await cubit.restart();

    expect(lifecycle.closeCalls, 1);
  });

  test('copyWith, clearError and equality', () {
    const entries = [
      DirectoryEntry(name: 'dry_devil', path: '/var/log/dry_devil'),
    ];
    final updated = const SettingsState().copyWith(
      settings: const AppSettings(logDirectory: '/tmp/logs'),
      browsePath: '/tmp/logs',
      directories: entries,
      isLoading: false,
      isBrowsing: true,
      isSaving: true,
      saved: true,
      writable: true,
      error: const NotFound('boom'),
    );

    expect(updated.settings.logDirectory, '/tmp/logs');
    expect(updated.browsePath, '/tmp/logs');
    expect(updated.directories, entries);
    expect(updated.isLoading, isFalse);
    expect(updated.isBrowsing, isTrue);
    expect(updated.isSaving, isTrue);
    expect(updated.saved, isTrue);
    expect(updated.writable, isTrue);
    expect(updated.error, const NotFound('boom'));
    expect(updated.props, contains(Object.hashAll(entries)));

    final cleared = updated.copyWith(clearError: true);
    expect(cleared.error, isNull);
    expect(updated.copyWith(), updated);

    final equal = SettingsState(
      settings: const AppSettings(logDirectory: '/tmp/logs'),
      browsePath: '/tmp/logs',
      directories: entries,
      isLoading: false,
      isBrowsing: true,
      isSaving: true,
      saved: true,
      writable: true,
      error: const NotFound('boom'),
    );
    expect(equal, updated);
    expect(equal.hashCode, updated.hashCode);
    expect(equal, isNot(updated.copyWith(browsePath: '/other')));
  });
}
