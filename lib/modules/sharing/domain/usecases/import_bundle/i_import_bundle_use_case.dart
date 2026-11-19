import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';

/// Materializa un paquete `.ddshare` como historial local propio.
abstract interface class IImportBundleUseCase {
  Future<ImportBundleOutput> execute(ImportBundleInput input);
}
