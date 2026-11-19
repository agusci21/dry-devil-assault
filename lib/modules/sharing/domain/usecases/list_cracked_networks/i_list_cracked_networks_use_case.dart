import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_output.dart';

/// Lista las contraseñas recuperadas, propias e importadas.
abstract interface class IListCrackedNetworksUseCase {
  Future<ListCrackedNetworksOutput> execute(ListCrackedNetworksInput input);
}
