import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_output.dart';

/// Descarga un paquete de un peer y, si corresponde, lo importa en el historial
/// local.
abstract interface class IFetchBundleUseCase {
  Future<FetchBundleOutput> execute(FetchBundleInput input);
}
