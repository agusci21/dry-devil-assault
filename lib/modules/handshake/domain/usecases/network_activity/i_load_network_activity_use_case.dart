import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/input/load_network_activity_input.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/output/load_network_activity_output.dart';

/// Calcula la última captura, el último crackeo y el último fallo por red.
///
/// Es de solo lectura: no escribe en Hive ni toca procesos. La usan la UI local
/// y cualquier otra superficie que necesite resaltar la actividad de una red.
abstract interface class ILoadNetworkActivityUseCase {
  Future<LoadNetworkActivityOutput> execute(LoadNetworkActivityInput input);
}
