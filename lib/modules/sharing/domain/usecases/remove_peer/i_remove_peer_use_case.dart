import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/input_output/remove_peer/remove_peer_output.dart';

/// Borra un peer de la libreta; un id desconocido es `NotFound`.
abstract interface class IRemovePeerUseCase {
  Future<RemovePeerOutput> execute(RemovePeerInput input);
}
