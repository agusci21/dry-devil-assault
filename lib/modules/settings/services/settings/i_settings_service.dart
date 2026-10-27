import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/check_writable/check_writable_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/list_directories/list_directories_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_input.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/save_settings/save_settings_output.dart';

/// Application service for the settings screen.
///
/// Reads and persists [AppSettings] through the repository and validates the
/// log directory through the filesystem boundary.
abstract interface class ISettingsService {
  Future<LoadSettingsOutput> load(LoadSettingsInput input);

  Future<SaveSettingsOutput> save(SaveSettingsInput input);

  Future<ListDirectoriesOutput> listDirectories(ListDirectoriesInput input);

  Future<CheckWritableOutput> checkWritable(CheckWritableInput input);

  /// Returns the normalized parent of [path]; the root is its own parent.
  String parentOf(String path);
}
