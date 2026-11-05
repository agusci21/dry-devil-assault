import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/filesystem/i_directory_browser.dart';
import 'package:dry_devil/modules/settings/repositories/i_settings_repository.dart';
import 'package:dry_devil/modules/settings/repositories/query/read_settings_query.dart';
import 'package:dry_devil/modules/settings/repositories/query/save_settings_command.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_output.dart';

/// `ISettingsService` implementation.
///
/// Validates the debug port and the log directory before persisting, and
/// translates repository/filesystem `Result`s into service outputs.
final class SettingsService implements ISettingsService {
  SettingsService({
    required ISettingsRepository repository,
    required IDirectoryBrowser directoryBrowser,
  }) : _repository = repository,
       _directoryBrowser = directoryBrowser;

  final ISettingsRepository _repository;
  final IDirectoryBrowser _directoryBrowser;

  @override
  Future<LoadSettingsOutput> load(LoadSettingsInput input) async {
    final result = await _repository.read(const ReadSettingsQuery());
    return result.fold(
      onSuccess: LoadSettingsSuccess.new,
      onFailure: LoadSettingsFailed.new,
    );
  }

  @override
  Future<SaveSettingsOutput> save(SaveSettingsInput input) async {
    final settings = input.settings;
    if (settings.debugHttpPort < 1 || settings.debugHttpPort > 65535) {
      return const SaveSettingsFailed(InvalidOperation('invalid_debug_port'));
    }
    if (settings.remoteHttpPort < 1 || settings.remoteHttpPort > 65535) {
      return const SaveSettingsFailed(
        InvalidOperation('invalid_remote_http_port'),
      );
    }
    if (settings.remoteHttpsPort < 1 || settings.remoteHttpsPort > 65535) {
      return const SaveSettingsFailed(
        InvalidOperation('invalid_remote_https_port'),
      );
    }
    if (settings.remoteHttpPort == settings.remoteHttpsPort) {
      return const SaveSettingsFailed(
        InvalidOperation('remote_ports_must_differ'),
      );
    }

    var finalSettings = settings;
    final logDirectory = settings.logDirectory;
    if (logDirectory != null) {
      final listing = await listDirectories(ListDirectoriesInput(logDirectory));
      switch (listing) {
        case ListDirectoriesFailed(:final error):
          return SaveSettingsFailed(error);
        case ListDirectoriesSuccess(:final path):
          final probe = await checkWritable(CheckWritableInput(path));
          switch (probe) {
            case CheckWritableFailed(:final error):
              return SaveSettingsFailed(error);
            case CheckWritableSuccess(:final writable):
              if (!writable) {
                return const SaveSettingsFailed(
                  InvalidOperation('log_directory_not_writable'),
                );
              }
              finalSettings = settings.copyWith(logDirectory: path);
          }
      }
    }

    final result = await _repository.save(SaveSettingsCommand(finalSettings));
    return result.fold(
      onSuccess: (_) =>
          SaveSettingsSuccess(settings: finalSettings, persisted: true),
      onFailure: SaveSettingsFailed.new,
    );
  }

  @override
  Future<ListDirectoriesOutput> listDirectories(
    ListDirectoriesInput input,
  ) async {
    final result = await _directoryBrowser.list(input.path);
    return result.fold(
      onSuccess: (directories) =>
          ListDirectoriesSuccess(path: input.path, directories: directories),
      onFailure: ListDirectoriesFailed.new,
    );
  }

  @override
  Future<CheckWritableOutput> checkWritable(CheckWritableInput input) async {
    final result = await _directoryBrowser.isWritable(input.path);
    return result.fold(
      onSuccess: CheckWritableSuccess.new,
      onFailure: CheckWritableFailed.new,
    );
  }

  @override
  String parentOf(String path) => _directoryBrowser.parentOf(path);
}
