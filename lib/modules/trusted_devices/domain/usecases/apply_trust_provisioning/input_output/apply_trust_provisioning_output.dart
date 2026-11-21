import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// Input for `IApplyTrustProvisioningUseCase`.
final class ApplyTrustProvisioningInput {
  const ApplyTrustProvisioningInput({
    required this.deviceId,
    required this.data,
  });

  /// Trusted peer that sent the provisioning data.
  final String deviceId;

  /// WiFi and/or Bluetooth configuration to apply locally.
  final TrustProvisioningData data;
}

/// Result of applying provisioning data.
sealed class ApplyTrustProvisioningOutput {
  const ApplyTrustProvisioningOutput();
}

final class ApplyTrustProvisioningSuccess extends ApplyTrustProvisioningOutput {
  ApplyTrustProvisioningSuccess({
    required List<ProvisioningKind> appliedKinds,
    this.ssid,
    this.bluetoothAddress,
  }) : appliedKinds = List<ProvisioningKind>.unmodifiable(appliedKinds);

  /// Services that were applied.
  final List<ProvisioningKind> appliedKinds;

  /// Network that was requested, when WiFi was applied.
  final String? ssid;

  /// Bluetooth address stored for the peer, when BT was applied.
  final String? bluetoothAddress;
}

final class ApplyTrustProvisioningFailed extends ApplyTrustProvisioningOutput {
  const ApplyTrustProvisioningFailed(this.error);

  final AppError error;
}
