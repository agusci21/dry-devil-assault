import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_sharing_bundles_store.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/i_sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';

/// `ISharingBundlesRepository` sobre [ISharingBundlesStore].
///
/// El `.ddshare` vive en disco; este repositorio solo persiste el historial y
/// el resumen del manifest. Los documentos corruptos se ignoran y se cuentan.
final class SharingBundlesRepository implements ISharingBundlesRepository {
  SharingBundlesRepository({
    required ISharingBundlesStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  final ISharingBundlesStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<bool>> save(SaveBundleCommand command) async {
    try {
      final bundle = command.bundle;
      await _store.write(bundle.id, bundle.toMap());
      _logger.info(
        'sharing.bundle_saved',
        'Paquete de intercambio guardado en el historial.',
        data: <String, Object?>{
          'id': bundle.id,
          'bundleId': bundle.bundleId,
          'direction': bundle.direction.name,
          'status': bundle.status.name,
        },
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'sharing.bundle_save_failed',
        CouldNotExecute('sharing_bundle_save_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<SharingBundle>>> findAll(FindAllBundlesQuery query) async {
    try {
      final bundles = await _readAll();
      final direction = query.direction;
      final filtered = direction == null
          ? bundles
          : bundles.where((bundle) => bundle.direction == direction).toList();
      filtered.sort(_compareNewestFirst);
      return Success(filtered);
    } catch (error) {
      return _failure(
        'sharing.bundles_load_failed',
        CouldNotExecute('sharing_bundles_load_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<SharingBundle?>> findOne(FindBundleQuery query) async {
    try {
      final bundleId = query.bundleId.trim();
      if (bundleId.isEmpty) return const Success<SharingBundle?>(null);
      final bundles = await _readAll();
      final matches = bundles
          .where((bundle) => bundle.bundleId == bundleId)
          .toList();
      if (matches.isEmpty) return const Success<SharingBundle?>(null);
      matches.sort(_compareNewestFirst);
      return Success<SharingBundle?>(matches.first);
    } catch (error) {
      return _failure(
        'sharing.bundle_load_failed',
        CouldNotExecute('sharing_bundle_load_failed', details: '$error'),
      );
    }
  }

  Future<List<SharingBundle>> _readAll() async {
    final documents = await _store.readAll();
    final bundles = <SharingBundle>[];
    var corrupt = 0;
    for (final document in documents) {
      final bundle = SharingBundle.fromMap(document);
      if (bundle == null) {
        corrupt++;
        continue;
      }
      bundles.add(bundle);
    }
    if (corrupt > 0) {
      _logger.warning(
        'sharing.bundle_corrupt_ignored',
        'Documentos de paquetes corruptos ignorados.',
        data: <String, Object?>{'corrupt': corrupt},
      );
    }
    return bundles;
  }

  int _compareNewestFirst(SharingBundle a, SharingBundle b) {
    final byDate = b.createdAt.compareTo(a.createdAt);
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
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
