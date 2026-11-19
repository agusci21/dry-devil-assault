import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';

/// Contrato de persistencia del historial de paquetes `.ddshare`.
abstract interface class ISharingBundlesRepository {
  Future<Result<bool>> save(SaveBundleCommand command);

  Future<Result<List<SharingBundle>>> findAll(FindAllBundlesQuery query);

  /// Devuelve `Success(null)` cuando no existe un paquete con ese `bundleId`.
  Future<Result<SharingBundle?>> findOne(FindBundleQuery query);
}
