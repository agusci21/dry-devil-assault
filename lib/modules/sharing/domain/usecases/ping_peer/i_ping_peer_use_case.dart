import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/input_output/ping_peer/ping_peer_output.dart';

/// Comprueba que un peer de la libreta responde y refresca su última visita.
abstract interface class IPingPeerUseCase {
  Future<PingPeerOutput> execute(PingPeerInput input);
}
