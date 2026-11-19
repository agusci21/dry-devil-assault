import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_output.dart';

/// Valida un enlace de pareo o los datos manuales y guarda el peer en la
/// libreta. No abre conexión ni descubre equipos.
abstract interface class IAddPeerUseCase {
  Future<AddPeerOutput> execute(AddPeerInput input);
}
