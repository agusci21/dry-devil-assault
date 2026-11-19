import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_output.dart';

/// Lista el historial de paquetes `.ddshare` exportados/importados.
abstract interface class IListBundlesUseCase {
  Future<ListBundlesOutput> execute(ListBundlesInput input);
}
