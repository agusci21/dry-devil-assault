import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/input_output/list_remote_bundles/list_remote_bundles_output.dart';

/// Lista los paquetes que un peer de la libreta tiene disponibles.
abstract interface class IListRemoteBundlesUseCase {
  Future<ListRemoteBundlesOutput> execute(ListRemoteBundlesInput input);
}
