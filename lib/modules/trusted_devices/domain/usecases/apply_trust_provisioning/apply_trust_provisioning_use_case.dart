import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/i_apply_trust_provisioning_use_case.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/input_output/apply_trust_provisioning_output.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/query/trusted_device_queries.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/i_connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_output.dart';

/// Applies WiFi and Bluetooth data received over the trust provisioning channel.
///
/// Bluetooth is applied first (it only updates the local trust book); WiFi is
/// applied last because joining a network can change the transport used by the
/// peer. A failure is returned as [AppError] and never includes the PSK.
final class ApplyTrustProvisioningUseCase
    implements IApplyTrustProvisioningUseCase {
  ApplyTrustProvisioningUseCase({
    required IConnectWifiNetworkUseCase connectWifi,
    required ITrustedDevicesRepository devices,
  }) : _connectWifi = connectWifi,
       _devices = devices;

  final IConnectWifiNetworkUseCase _connectWifi;
  final ITrustedDevicesRepository _devices;

  @override
  Future<ApplyTrustProvisioningOutput> execute(
    ApplyTrustProvisioningInput input,
  ) async {
    final applied = <ProvisioningKind>[];
    String? bluetoothAddress;

    final bluetooth = input.data.bluetooth;
    if (bluetooth != null) {
      final found = await _devices.findByDeviceId(
        FindTrustedDeviceQuery(deviceId: input.deviceId),
      );
      if (found is Failure<TrustedDevice?>) {
        return ApplyTrustProvisioningFailed(found.error);
      }
      final device = (found as Success<TrustedDevice?>).value;
      if (device == null) {
        return const ApplyTrustProvisioningFailed(
          NotFound('trusted_device_not_found'),
        );
      }

      final endpoints = _mergeBluetoothEndpoints(device, bluetooth);
      final updated = TrustedDevice(
        id: device.id,
        deviceId: device.deviceId,
        label: device.label,
        fingerprint: device.fingerprint,
        transport: device.transport,
        pairedAt: device.pairedAt,
        lastSeenAt: device.lastSeenAt,
        address: device.address,
        port: device.port,
        publicKey: device.publicKey,
        endpoints: endpoints,
        lastTransport: PairingTransport.bt,
        role: device.role,
      );
      final saved = await _devices.save(
        SaveTrustedDeviceCommand(device: updated),
      );
      if (saved is Failure<bool>) {
        return ApplyTrustProvisioningFailed(saved.error);
      }
      applied.add(ProvisioningKind.bluetooth);
      bluetoothAddress = bluetooth.mac;
    }

    final wifi = input.data.wifi;
    String? ssid;
    if (wifi != null) {
      final output = await _connectWifi.execute(
        ConnectWifiNetworkInput(
          ssid: wifi.ssid,
          password: wifi.psk.isEmpty ? null : wifi.psk,
        ),
      );
      switch (output) {
        case ConnectWifiNetworkSuccess():
          applied.add(ProvisioningKind.wifi);
          ssid = wifi.ssid;
        case ConnectWifiNetworkFailed(:final error):
          return ApplyTrustProvisioningFailed(error);
      }
    }

    if (applied.isEmpty) {
      return const ApplyTrustProvisioningFailed(
        InvalidOperation('trust_provisioning_empty'),
      );
    }

    return ApplyTrustProvisioningSuccess(
      appliedKinds: applied,
      ssid: ssid,
      bluetoothAddress: bluetoothAddress,
    );
  }

  /// Adds the peer's BT address and advertised endpoints without duplicates.
  List<TrustedEndpoint> _mergeBluetoothEndpoints(
    TrustedDevice device,
    TrustProvisioningBluetooth bluetooth,
  ) {
    final byKey = <String, TrustedEndpoint>{};
    for (final endpoint in device.endpoints) {
      byKey[_endpointKey(endpoint)] = endpoint;
    }
    final direct = TrustedEndpoint(
      transport: PairingTransport.bt,
      host: bluetooth.mac,
      priority: 0,
    );
    byKey[_endpointKey(direct)] = direct;
    for (final endpoint in bluetooth.endpoints) {
      byKey[_endpointKey(endpoint)] = endpoint;
    }
    return List<TrustedEndpoint>.unmodifiable(byKey.values);
  }

  static String _endpointKey(TrustedEndpoint endpoint) =>
      '${endpoint.transport.wireName}|${endpoint.host.toLowerCase()}|'
      '${endpoint.port ?? ''}';
}
