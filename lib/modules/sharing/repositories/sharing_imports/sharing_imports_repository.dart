import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_sharing_imports_store.dart';
import 'package:dry_devil/modules/sharing/entities/imported_ref.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_imports/i_sharing_imports_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_imports/query/sharing_import_queries.dart';

/// `ISharingImportsRepository` sobre [ISharingImportsStore].
///
/// La clave `<bundleId>:<kind>:<sourceRecordId>` es la única fuente de
/// idempotencia: un documento presente significa que la captura o el job ya
/// fue materializado.
final class SharingImportsRepository implements ISharingImportsRepository {
  SharingImportsRepository({
    required ISharingImportsStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  final ISharingImportsStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<bool>> register(RegisterImportCommand command) async {
    try {
      final ref = command.ref;
      await _store.write(ref.id, ref.toMap());
      _logger.info(
        'sharing.import_registered',
        'Importación registrada para idempotencia.',
        data: <String, Object?>{
          'key': ref.id,
          'bundleId': ref.bundleId,
          'kind': ref.kind.name,
          'sourceRecordId': ref.sourceRecordId,
        },
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'sharing.import_register_failed',
        CouldNotExecute('sharing_import_register_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<bool>> has(HasImportQuery query) async {
    try {
      final key = query.key.trim();
      if (key.isEmpty) return const Success(false);
      final document = await _store.read(key);
      return Success(document != null);
    } catch (error) {
      return _failure(
        'sharing.import_lookup_failed',
        CouldNotExecute('sharing_import_lookup_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<ImportedRef?>> find(FindImportQuery query) async {
    try {
      final key = query.key.trim();
      if (key.isEmpty) return const Success<ImportedRef?>(null);
      final document = await _store.read(key);
      if (document == null) return const Success<ImportedRef?>(null);
      return Success<ImportedRef?>(ImportedRef.fromMap(document));
    } catch (error) {
      return _failure(
        'sharing.import_lookup_failed',
        CouldNotExecute('sharing_import_lookup_failed', details: '$error'),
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
