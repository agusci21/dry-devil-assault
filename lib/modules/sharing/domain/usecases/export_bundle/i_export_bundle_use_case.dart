import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_output.dart';

/// Exporta una captura o un job a un paquete `.ddshare` y lo registra en el
/// historial local.
abstract interface class IExportBundleUseCase {
  Future<ExportBundleOutput> execute(ExportBundleInput input);
}
