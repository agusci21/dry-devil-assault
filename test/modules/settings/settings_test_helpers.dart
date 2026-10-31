import 'package:dry_devil/integrations/storage/i_settings_store.dart';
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

/// Deterministic [ISettingsService] for shell/DI tests.
///
/// It never touches the filesystem: the listing is always `/` with no
/// subdirectories and every directory is reported as writable.
final class FakeSettingsService implements ISettingsService {
  int loadCalls = 0;
  int saveCalls = 0;
  AppSettings? lastSavedSettings;

  @override
  Future<LoadSettingsOutput> load(LoadSettingsInput input) async {
    loadCalls++;
    return const LoadSettingsSuccess(AppSettings.defaults);
  }

  @override
  Future<SaveSettingsOutput> save(SaveSettingsInput input) async {
    saveCalls++;
    lastSavedSettings = input.settings;
    return SaveSettingsSuccess(settings: input.settings, persisted: true);
  }

  @override
  Future<ListDirectoriesOutput> listDirectories(
    ListDirectoriesInput input,
  ) async =>
      const ListDirectoriesSuccess(path: '/', directories: <DirectoryEntry>[]);

  @override
  Future<CheckWritableOutput> checkWritable(CheckWritableInput input) async =>
      const CheckWritableSuccess(true);

  @override
  String parentOf(String path) => '/';
}

/// In-memory [ISettingsStore] for DI tests.
final class FakeSettingsStore implements ISettingsStore {
  FakeSettingsStore([this.values]);

  Map<String, Object?>? values;

  @override
  Future<Map<String, Object?>?> read() async => values;

  @override
  Future<void> write(Map<String, Object?> values) async {
    this.values = values;
  }
}
