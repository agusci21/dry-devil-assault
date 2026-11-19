import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/entities/imported_ref.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_imports/query/sharing_import_queries.dart';

/// Contrato de persistencia de la idempotencia de importaciones.
abstract interface class ISharingImportsRepository {
  Future<Result<bool>> register(RegisterImportCommand command);

  Future<Result<bool>> has(HasImportQuery query);

  /// Devuelve `Success(null)` cuando la clave todavía no fue importada.
  Future<Result<ImportedRef?>> find(FindImportQuery query);
}
