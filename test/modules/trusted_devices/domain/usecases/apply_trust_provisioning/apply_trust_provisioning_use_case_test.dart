import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/apply_trust_provisioning_use_case.dart';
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

void main() {
  final now = DateTime.utc(2026, 11, 21, 12);
  final device = TrustedDevice(
    id: 'peer-1',
    deviceId: 'peer-1',
    label: 'PC',
    fingerprint: 'a' * 64,
    transport: TrustTransport.http,
    pairedAt: now,
    lastSeenAt: now,
    address: '192.168.1.10',
    port: 8768,
    endpoints: <TrustedEndpoint>[
      TrustedEndpoint(
        transport: PairingTransport.http,
        host: '192.168.1.10',
        port: 8768,
      ),
    ],
  );

  test('WiFi + BT: guarda endpoint, conserva HTTP y conecta WiFi', () async {
    final repo = _FakeRepository(device);
    final wifi = _FakeConnectWifi();
    final useCase = ApplyTrustProvisioningUseCase(
      connectWifi: wifi,
      devices: repo,
    );

    final output = await useCase.execute(
      ApplyTrustProvisioningInput(
        deviceId: device.deviceId,
        data: TrustProvisioningData(
          wifi: TrustProvisioningWifi(
            ssid: 'Casa',
            security: 'wpa-psk',
            psk: 'secreto',
          ),
          bluetooth: TrustProvisioningBluetooth(
            mac: 'AA:BB:CC:DD:EE:FF',
            channel: 2,
            bridge: true,
          ),
        ),
      ),
    );

    expect(output, isA<ApplyTrustProvisioningSuccess>());
    final success = output as ApplyTrustProvisioningSuccess;
    expect(success.appliedKinds, [
      ProvisioningKind.bluetooth,
      ProvisioningKind.wifi,
    ]);
    expect(success.ssid, 'Casa');
    expect(success.bluetoothAddress, 'AA:BB:CC:DD:EE:FF');
    expect(wifi.input?.ssid, 'Casa');
    expect(wifi.input?.password, 'secreto');
    expect(repo.saved, isNotNull);
    expect(repo.saved!.address, '192.168.1.10');
    expect(repo.saved!.port, 8768);
    expect(repo.saved!.lastTransport, PairingTransport.bt);
    expect(
      repo.saved!.endpoints.any(
        (endpoint) =>
            endpoint.transport == PairingTransport.bt &&
            endpoint.host == 'AA:BB:CC:DD:EE:FF',
      ),
      isTrue,
    );
    expect(
      repo.saved!.endpoints.any(
        (endpoint) => endpoint.transport == PairingTransport.http,
      ),
      isTrue,
    );
    expect(repo.saved!.toString().contains('secreto'), isFalse);
  });

  test('red abierta: conecta sin password', () async {
    final repo = _FakeRepository(device);
    final wifi = _FakeConnectWifi();
    final useCase = ApplyTrustProvisioningUseCase(
      connectWifi: wifi,
      devices: repo,
    );

    final output = await useCase.execute(
      ApplyTrustProvisioningInput(
        deviceId: device.deviceId,
        data: TrustProvisioningData(
          wifi: TrustProvisioningWifi(
            ssid: 'Abierta',
            security: 'open',
            psk: '',
          ),
        ),
      ),
    );

    expect(output, isA<ApplyTrustProvisioningSuccess>());
    expect(wifi.input?.password, isNull);
    expect(repo.saved, isNull);
  });

  test('fallo de WiFi se devuelve y no se silencia', () async {
    final repo = _FakeRepository(device);
    final wifi = _FakeConnectWifi(
      output: const ConnectWifiNetworkFailed(
        CouldNotExecute('wifi_connect_failed'),
      ),
    );
    final useCase = ApplyTrustProvisioningUseCase(
      connectWifi: wifi,
      devices: repo,
    );

    final output = await useCase.execute(
      ApplyTrustProvisioningInput(
        deviceId: device.deviceId,
        data: TrustProvisioningData(
          wifi: TrustProvisioningWifi(
            ssid: 'Casa',
            security: 'wpa-psk',
            psk: 'secreto',
          ),
        ),
      ),
    );

    expect(output, isA<ApplyTrustProvisioningFailed>());
    expect(
      (output as ApplyTrustProvisioningFailed).error.code,
      'wifi_connect_failed',
    );
  });

  test('BT con dispositivo desconocido falla sin tocar WiFi', () async {
    final repo = _FakeRepository(null);
    final wifi = _FakeConnectWifi();
    final useCase = ApplyTrustProvisioningUseCase(
      connectWifi: wifi,
      devices: repo,
    );

    final output = await useCase.execute(
      ApplyTrustProvisioningInput(
        deviceId: device.deviceId,
        data: TrustProvisioningData(
          bluetooth: TrustProvisioningBluetooth(
            mac: 'AA:BB:CC:DD:EE:FF',
            channel: 2,
          ),
        ),
      ),
    );

    expect(output, isA<ApplyTrustProvisioningFailed>());
    expect(
      (output as ApplyTrustProvisioningFailed).error.code,
      'trusted_device_not_found',
    );
    expect(wifi.input, isNull);
  });
}

final class _FakeConnectWifi implements IConnectWifiNetworkUseCase {
  _FakeConnectWifi({this.output = const ConnectWifiNetworkSuccess()});

  final ConnectWifiNetworkOutput output;
  ConnectWifiNetworkInput? input;

  @override
  Future<ConnectWifiNetworkOutput> execute(
    ConnectWifiNetworkInput input,
  ) async {
    this.input = input;
    return output;
  }
}

final class _FakeRepository implements ITrustedDevicesRepository {
  _FakeRepository(this.device);

  TrustedDevice? device;
  TrustedDevice? saved;

  @override
  Future<Result<bool>> delete(DeleteTrustedDeviceCommand command) async {
    device = null;
    return const Success<bool>(true);
  }

  @override
  Future<Result<List<TrustedDevice>>> findAll(
    FindAllTrustedDevicesQuery query,
  ) async => Success<List<TrustedDevice>>([?device]);

  @override
  Future<Result<TrustedDevice?>> findByDeviceId(
    FindTrustedDeviceQuery query,
  ) async {
    return Success<TrustedDevice?>(
      device?.deviceId == query.deviceId ? device : null,
    );
  }

  @override
  Future<Result<bool>> save(SaveTrustedDeviceCommand command) async {
    saved = command.device;
    device = command.device;
    return const Success<bool>(true);
  }
}
