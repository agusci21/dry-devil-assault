import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/integrations/app_lifecycle/i_app_lifecycle.dart';
import 'package:dry_devil/modules/settings/components/settings_panel/cubit/settings_state.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';
import 'package:dry_devil/modules/settings/services/settings/i_settings_service.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_output.dart';

/// Coordinates reading, editing and persisting the application settings.
final class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit({
    required ISettingsService service,
    required IAppLifecycle lifecycle,
  }) : _service = service,
       _lifecycle = lifecycle,
       super(const SettingsState());

  final ISettingsService _service;
  final IAppLifecycle _lifecycle;

  /// Loads the persisted settings and points the picker at the log directory.
  Future<void> load() async {
    emit(state.copyWith(isLoading: true, saved: false, clearError: true));

    final output = await _service.load(const LoadSettingsInput());
    switch (output) {
      case LoadSettingsSuccess(:final settings):
        emit(state.copyWith(settings: settings, isLoading: false));
        await browse(settings.logDirectory ?? AppConstants.defaultLogDirectory);
      case LoadSettingsFailed(:final error):
        emit(state.copyWith(isLoading: false, error: error));
        // Keep the load error visible while the fallback listing is attempted;
        // a listing failure replaces it with its own, more specific error.
        await browse('/', clearError: false);
    }
  }

  /// Lists [path] and probes whether it accepts a new file.
  ///
  /// [clearError] is false when the caller already surfaced a more relevant
  /// error (the initial load) that should survive a successful listing.
  Future<void> browse(String path, {bool clearError = true}) async {
    emit(state.copyWith(isBrowsing: true, clearError: clearError));

    final listing = await _service.listDirectories(ListDirectoriesInput(path));
    switch (listing) {
      case ListDirectoriesFailed(:final error):
        emit(state.copyWith(isBrowsing: false, error: error));
      case ListDirectoriesSuccess(:final path, :final directories):
        final probe = await _service.checkWritable(CheckWritableInput(path));
        switch (probe) {
          case CheckWritableSuccess(:final writable):
            emit(
              state.copyWith(
                browsePath: path,
                directories: directories,
                writable: writable,
                isBrowsing: false,
              ),
            );
          case CheckWritableFailed(:final error):
            emit(
              state.copyWith(
                browsePath: path,
                directories: directories,
                writable: false,
                isBrowsing: false,
                error: error,
              ),
            );
        }
    }
  }

  Future<void> openDirectory(DirectoryEntry entry) => browse(entry.path);

  Future<void> goUp() => browse(_service.parentOf(state.browsePath));

  /// Picks the directory currently shown by the picker as the log directory.
  void selectCurrentDirectory() {
    _updateSettings(state.settings.copyWith(logDirectory: state.browsePath));
  }

  /// Falls back to the platform default log directory.
  void clearLogDirectory() {
    _updateSettings(state.settings.copyWith(clearLogDirectory: true));
  }

  void setLogLevel(AppLogLevel level) {
    _updateSettings(state.settings.copyWith(logLevel: level));
  }

  void setDebugEnabled(bool enabled) {
    _updateSettings(state.settings.copyWith(debugHttpEnabled: enabled));
  }

  void setDebugPort(int port) {
    final clamped = port < 1 ? 1 : (port > 65535 ? 65535 : port);
    _updateSettings(state.settings.copyWith(debugHttpPort: clamped));
  }

  /// Switches the visible section. Navigation is not an edit, so it never
  /// touches [saved].
  void selectSection(SettingsSection section) {
    if (section == state.section) return;
    emit(state.copyWith(section: section));
  }

  /// Moves to the next section, wrapping around at the end.
  void nextSection() {
    final values = SettingsSection.values;
    final next = (state.section.index + 1) % values.length;
    selectSection(values[next]);
  }

  /// Moves to the previous section, wrapping around at the start.
  void previousSection() {
    final values = SettingsSection.values;
    final previous = (state.section.index - 1 + values.length) % values.length;
    selectSection(values[previous]);
  }

  /// Selects how much Nmap assistance Bettercap may use.
  void setNmapAssistLevel(NmapAssistLevel level) {
    _updateSettings(state.settings.copyWith(bettercapNmapAssistLevel: level));
  }

  /// Persists the current settings through the service.
  Future<void> save() async {
    emit(state.copyWith(isSaving: true, saved: false, clearError: true));

    final output = await _service.save(SaveSettingsInput(state.settings));
    switch (output) {
      case SaveSettingsSuccess(:final settings):
        emit(state.copyWith(settings: settings, isSaving: false, saved: true));
      case SaveSettingsFailed(:final error):
        emit(state.copyWith(isSaving: false, error: error));
    }
  }

  /// Restarts the kiosk process so the persisted settings take effect.
  Future<void> restart() => _lifecycle.close();

  void _updateSettings(AppSettings settings) {
    emit(state.copyWith(settings: settings, saved: false, clearError: true));
  }
}
