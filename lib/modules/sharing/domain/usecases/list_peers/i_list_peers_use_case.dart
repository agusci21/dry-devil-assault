import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/input_output/list_peers/list_peers_output.dart';

/// Lee la libreta de peers de intercambio.
abstract interface class IListPeersUseCase {
  Future<ListPeersOutput> execute(ListPeersInput input);
}
