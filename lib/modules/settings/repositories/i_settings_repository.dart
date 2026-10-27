import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/repositories/query/read_settings_query.dart';
import 'package:dry_devil/modules/settings/repositories/query/save_settings_command.dart';

/// Persistence contract for application settings.
abstract interface class ISettingsRepository {
  Future<Result<AppSettings>> read(ReadSettingsQuery query);

  Future<Result<bool>> save(SaveSettingsCommand command);
}
