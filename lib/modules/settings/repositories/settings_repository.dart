import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/repositories/i_settings_repository.dart';
import 'package:dry_devil/modules/settings/repositories/query/read_settings_query.dart';
import 'package:dry_devil/modules/settings/repositories/query/save_settings_command.dart';

/// [ISettingsRepository] implementation over [ISettingsStore].
final class SettingsRepository implements ISettingsRepository {
  SettingsRepository({required ISettingsStore store, IAppLogger? logger})
    : _store = store,
      _logger = logger ?? const NoopAppLogger();

  final ISettingsStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<AppSettings>> read(ReadSettingsQuery query) async {
    try {
      final values = await _store.read();
      if (values == null) return const Success(AppSettings.defaults);
      return Success(AppSettings.fromMap(values));
    } catch (error) {
      return _failure(
        'settings.read_failed',
        CouldNotExecute('settings_read_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<bool>> save(SaveSettingsCommand command) async {
    try {
      await _store.write(command.settings.toMap());
      return const Success(true);
    } catch (error) {
      return _failure(
        'settings.save_failed',
        CouldNotExecute('settings_save_failed', details: '$error'),
      );
    }
  }

  Failure<T> _failure<T>(String event, AppError error) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code},
    );
    return Failure<T>(error);
  }
}
