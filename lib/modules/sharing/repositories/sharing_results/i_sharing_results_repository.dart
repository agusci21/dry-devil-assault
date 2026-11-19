import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/query/sharing_result_queries.dart';

/// Contrato de persistencia y fusión de contraseñas recuperadas.
abstract interface class ISharingResultsRepository {
  /// Aplica [SharingConflictPolicy] por `hashKey`; una entrada inválida se
  /// cuenta en `skipped` y no aborta el resto del lote.
  Future<Result<MergeResultsSummary>> merge(MergeResultsCommand command);

  Future<Result<List<CrackedNetwork>>> findAll(FindAllResultsQuery query);

  Future<Result<List<CrackedNetwork>>> findByHashKeys(
    FindResultsByHashKeysQuery query,
  );
}
