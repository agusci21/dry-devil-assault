import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/i_remote_access_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/read_remote_access_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/save_remote_access_command.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// [IRemoteAccessRepository] over the shared [ISettingsStore].
///
/// It reuses the settings document so toggling remote access never clobbers
/// unrelated settings.
final class RemoteAccessRepository implements IRemoteAccessRepository {
  RemoteAccessRepository({required ISettingsStore store, IAppLogger? logger})
    : _store = store,
      _logger = logger ?? const NoopAppLogger();

  static const String readErrorCode = 'remote_access_read_failed';
  static const String saveErrorCode = 'remote_access_save_failed';

  final ISettingsStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<RemoteAccessConfig>> read(ReadRemoteAccessQuery query) async {
    try {
      final settings = await _readSettings();
      return Success(RemoteAccessConfig.fromSettings(settings));
    } catch (error) {
      return _failure(
        'remote_access.read_failed',
        CouldNotExecute(readErrorCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<bool>> save(SaveRemoteAccessCommand command) async {
    try {
      final settings = await _readSettings();
      final updated = command.config.applyTo(settings);
      await _store.write(updated.toMap());
      return const Success(true);
    } catch (error) {
      return _failure(
        'remote_access.save_failed',
        CouldNotExecute(saveErrorCode, details: '$error'),
      );
    }
  }

  Future<AppSettings> _readSettings() async {
    final values = await _store.read();
    if (values == null) return AppSettings.defaults;
    return AppSettings.fromMap(values);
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
