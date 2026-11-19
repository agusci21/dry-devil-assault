import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_output.dart';

/// Lista los `.ddshare` de la bandeja de entrada que aún no están registrados.
///
/// Devuelve un resumen liviano (nombre, ruta, tamaño y fecha) sin abrir ni
/// descifrar cada paquete; el manifest se lee al previsualizar o importar.
abstract interface class IListIncomingBundlesUseCase {
  Future<ListIncomingBundlesOutput> execute(ListIncomingBundlesInput input);
}
