import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/input_output/apply_trust_provisioning_output.dart';

/// Applies provisioning data received from a trusted peer.
abstract interface class IApplyTrustProvisioningUseCase {
  Future<ApplyTrustProvisioningOutput> execute(
    ApplyTrustProvisioningInput input,
  );
}
