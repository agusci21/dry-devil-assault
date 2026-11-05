import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_input.dart';
import 'package:dry_devil/modules/remote_control/services/provisioning/input_output/provision_remote/provision_remote_output.dart';

/// Caso de uso de aprovisionamiento headless de la API de control remoto.
abstract interface class IRemoteProvisioningService {
  /// Activa o desactiva la API y garantiza un token cuando corresponde.
  Future<ProvisionRemoteOutput> provision(ProvisionRemoteInput input);
}
