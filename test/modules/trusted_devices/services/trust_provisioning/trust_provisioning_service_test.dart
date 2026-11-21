// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/query/trusted_device_queries.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_event_bus/trust_event_bus.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_provisioning_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_trust_provisioning_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/trust_provisioning_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/nonce_store.dart';

void main() {
  const crypto = CryptoEngine();
  const httpTransport = PairingTransport.http;
  const btTransport = PairingTransport.bt;
  const psk = 'super-secret-lab-psk';
  const btMac = 'AA:BB:CC:DD:EE:FF';
  const btEndpoint = TrustedEndpoint(transport: btTransport, host: btMac);

  late _Clock clockA;
  late _Clock clockB;

  setUp(() {
    clockA = _Clock(DateTime.utc(2026, 6, 1, 12));
    clockB = _Clock(clockA.now);
  });

  Future<LocalIdentity> makeIdentity(String name) async {
    final keys = await crypto.generateKeyPair();
    return LocalIdentity(
      deviceId: crypto.guidV4(),
      publicKey: keys.publicKey,
      privateKey: keys.privateKey,
      keyId: crypto.sha256Hex(keys.publicKey),
      createdAt: DateTime.utc(2026),
      name: name,
    );
  }

  TrustedDevice deviceFor(
    LocalIdentity identity, {
    required PairingTransport transport,
  }) {
    final isHttp = transport == httpTransport;
    final address = isHttp ? '192.0.2.10' : btMac;
    final endpoint = isHttp
        ? TrustedEndpoint(transport: httpTransport, host: address, port: 8768)
        : TrustedEndpoint(transport: btTransport, host: address);
    return TrustedDevice(
      id: identity.deviceId,
      deviceId: identity.deviceId,
      label: identity.name,
      fingerprint: identity.keyId,
      transport: isHttp ? TrustTransport.http : TrustTransport.bluetooth,
      pairedAt: DateTime.utc(2026),
      lastSeenAt: DateTime.utc(2026),
      address: address,
      port: isHttp ? 8768 : null,
      publicKey: identity.publicKey,
      endpoints: <TrustedEndpoint>[endpoint],
      lastTransport: transport,
    );
  }

  Future<_Harness> makeHarness({
    PairingTransport transport = httpTransport,
  }) async {
    final identityA = await makeIdentity('node-a');
    final identityB = await makeIdentity('node-b');
    final serviceA = TrustedIdentityService(
      store: _FakeIdentityStore(identityA),
      crypto: crypto,
      name: identityA.name,
    );
    final serviceB = TrustedIdentityService(
      store: _FakeIdentityStore(identityB),
      crypto: crypto,
      name: identityB.name,
    );
    final repoA = _FakeTrustedDevicesRepository();
    final repoB = _FakeTrustedDevicesRepository();
    final loggerA = _RecordingLogger();
    final loggerB = _RecordingLogger();
    final eventsA = TrustEventBus(now: () => clockA.now);
    final eventsB = TrustEventBus(now: () => clockB.now);
    late final TrustProvisioningService engineA;
    late final TrustProvisioningService engineB;
    final clientA = _LoopbackProvisioningPeerClient(target: () => engineB);
    final clientB = _LoopbackProvisioningPeerClient(target: () => engineA);

    engineA = TrustProvisioningService(
      devices: repoA,
      identity: serviceA,
      crypto: crypto,
      nonces: NonceStore(now: () => clockA.now),
      peerClient: clientA,
      events: eventsA,
      now: () => clockA.now,
      logger: loggerA,
    );
    engineB = TrustProvisioningService(
      devices: repoB,
      identity: serviceB,
      crypto: crypto,
      nonces: NonceStore(now: () => clockB.now),
      peerClient: clientB,
      events: eventsB,
      now: () => clockB.now,
      logger: loggerB,
    );

    repoA.devices[identityB.deviceId] = deviceFor(
      identityB,
      transport: transport,
    );
    repoB.devices[identityA.deviceId] = deviceFor(
      identityA,
      transport: transport,
    );

    return _Harness(
      identityA: identityA,
      identityB: identityB,
      identityServiceA: serviceA,
      identityServiceB: serviceB,
      a: engineA,
      b: engineB,
      repoA: repoA,
      repoB: repoB,
      clientA: clientA,
      clientB: clientB,
      loggerA: loggerA,
      loggerB: loggerB,
      eventsA: eventsA,
      eventsB: eventsB,
      clockA: clockA,
      clockB: clockB,
    );
  }

  TrustProvisioningWifi wifi() => TrustProvisioningWifi(
    ssid: 'lab-net',
    security: 'WPA2',
    psk: psk,
    hidden: true,
  );

  TrustProvisioningBluetooth bluetooth() => TrustProvisioningBluetooth(
    mac: btMac,
    channel: 3,
    bridge: true,
    endpoints: const <TrustedEndpoint>[btEndpoint],
  );

  test(
    'flujo completo WiFi+BT: pending, confirm, ready y PSK redactado',
    () async {
      final harness = await makeHarness();
      final requested = _success(
        await harness.a.requestProvisioning(
          deviceId: harness.identityB.deviceId,
          kinds: const <ProvisioningKind>[
            ProvisioningKind.wifi,
            ProvisioningKind.bluetooth,
          ],
        ),
      );
      expect(requested.transport, httpTransport);
      expect(requested.deviceId, harness.identityB.deviceId);

      final pending = _success(await harness.b.pendingRequests());
      expect(pending, hasLength(1));
      expect(pending.single.provisioningId, requested.provisioningId);
      expect(pending.single.transport, httpTransport);

      final data = TrustProvisioningData(wifi: wifi(), bluetooth: bluetooth());
      final confirmed = _success(
        await harness.b.confirmRequest(
          provisioningId: requested.provisioningId,
          data: data,
        ),
      );
      expect(confirmed.status, ProvisioningStatus.accepted);
      expect(confirmed.providedKinds, const <ProvisioningKind>[
        ProvisioningKind.wifi,
        ProvisioningKind.bluetooth,
      ]);
      expect(confirmed.missingKinds, isEmpty);

      final status = _success(
        await harness.a.provisioningStatus(requested.provisioningId),
      );
      expect(status.state, ProvisioningState.ready);
      expect(status.data, data);
      expect(status.providedKinds, confirmed.providedKinds);
      expect(status.missingKinds, isEmpty);

      // El secreto no se filtra por textos ni logs.
      expect(status.toString(), isNot(contains(psk)));
      expect(status.data.toString(), isNot(contains(psk)));
      expect(harness.loggerA.lines.join('\n'), isNot(contains(psk)));
      expect(harness.loggerB.lines.join('\n'), isNot(contains(psk)));

      expect(_success(await harness.b.pendingRequests()), isEmpty);
      final response = _success(
        await harness.b.responseFor(requested.provisioningId),
      );
      expect(response, isNotNull);
      expect(response!.status, ProvisioningStatus.accepted);
    },
  );

  test('rechazo: estado rejected sin datos', () async {
    final harness = await makeHarness();
    final requested = _success(
      await harness.a.requestProvisioning(
        deviceId: harness.identityB.deviceId,
        kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
      ),
    );

    final rejected = _success(
      await harness.b.rejectRequest(requested.provisioningId),
    );
    expect(rejected.status, ProvisioningStatus.rejected);
    expect(rejected.providedKinds, isEmpty);
    expect(rejected.missingKinds, const <ProvisioningKind>[
      ProvisioningKind.wifi,
    ]);

    final status = _success(
      await harness.a.provisioningStatus(requested.provisioningId),
    );
    expect(status.state, ProvisioningState.rejected);
    expect(status.data, isNull);
  });

  test('firma del pedido alterada: signature_invalid', () async {
    final harness = await makeHarness();
    harness.clientA.tamperRequestSignature = true;

    final result = await harness.a.requestProvisioning(
      deviceId: harness.identityB.deviceId,
      kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
    );
    expect(_error(result).code, TrustProvisioningErrorCodes.signatureInvalid);
  });

  test('pedido expirado con reloj del respondedor adelantado', () async {
    final harness = await makeHarness();
    harness.clockB.now = harness.clockA.now.add(const Duration(minutes: 5));

    final result = await harness.a.requestProvisioning(
      deviceId: harness.identityB.deviceId,
      kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
    );
    expect(_error(result).code, TrustProvisioningErrorCodes.expired);
  });

  test('replay de nonce con otro provisioningId: replay', () async {
    final harness = await makeHarness();
    _success(
      await harness.a.requestProvisioning(
        deviceId: harness.identityB.deviceId,
        kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
      ),
    );
    final original = harness.clientA.lastRequest!;

    final altered = _requestCopyWith(original, provisioningId: crypto.guidV4());
    final replayed = altered.copyWith(
      signature: await _signRequest(harness.identityServiceA, altered),
    );

    final result = await harness.b.receiveRequest(
      request: replayed,
      transport: httpTransport,
    );
    expect(_error(result).code, TrustProvisioningErrorCodes.replay);
  });

  test('reintento idéntico no duplica el pedido entrante', () async {
    final harness = await makeHarness();
    _success(
      await harness.a.requestProvisioning(
        deviceId: harness.identityB.deviceId,
        kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
      ),
    );
    final original = harness.clientA.lastRequest!;

    final first = _success(
      await harness.b.receiveRequest(
        request: original,
        transport: httpTransport,
      ),
    );
    final second = _success(
      await harness.b.receiveRequest(
        request: original,
        transport: httpTransport,
      ),
    );
    expect(second.provisioningId, first.provisioningId);
    expect(_success(await harness.b.pendingRequests()), hasLength(1));
  });

  test('dispositivo desconocido: trusted_device_not_found', () async {
    final harness = await makeHarness();
    harness.repoB.devices.remove(harness.identityA.deviceId);

    final result = await harness.a.requestProvisioning(
      deviceId: harness.identityB.deviceId,
      kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
    );
    expect(_error(result).code, TrustProvisioningErrorCodes.deviceNotFound);
  });

  test('solo Bluetooth: pedido y confirmación BT', () async {
    final harness = await makeHarness(transport: btTransport);
    final requested = _success(
      await harness.a.requestProvisioning(
        deviceId: harness.identityB.deviceId,
        kinds: const <ProvisioningKind>[ProvisioningKind.bluetooth],
      ),
    );
    expect(requested.transport, btTransport);

    final data = TrustProvisioningData(bluetooth: bluetooth());
    _success(
      await harness.b.confirmRequest(
        provisioningId: requested.provisioningId,
        data: data,
      ),
    );

    final status = _success(
      await harness.a.provisioningStatus(requested.provisioningId),
    );
    expect(status.state, ProvisioningState.ready);
    expect(status.data, data);
    expect(status.data!.wifi, isNull);
    expect(status.data!.bluetooth!.mac, btMac);
    expect(status.missingKinds, isEmpty);
  });

  test('WiFi+BT confirmado solo WiFi: falta BT', () async {
    final harness = await makeHarness();
    final requested = _success(
      await harness.a.requestProvisioning(
        deviceId: harness.identityB.deviceId,
        kinds: const <ProvisioningKind>[
          ProvisioningKind.wifi,
          ProvisioningKind.bluetooth,
        ],
      ),
    );
    final data = TrustProvisioningData(wifi: wifi());
    final confirmed = _success(
      await harness.b.confirmRequest(
        provisioningId: requested.provisioningId,
        data: data,
      ),
    );
    expect(confirmed.providedKinds, const <ProvisioningKind>[
      ProvisioningKind.wifi,
    ]);
    expect(confirmed.missingKinds, const <ProvisioningKind>[
      ProvisioningKind.bluetooth,
    ]);

    final status = _success(
      await harness.a.provisioningStatus(requested.provisioningId),
    );
    expect(status.state, ProvisioningState.ready);
    expect(status.data, data);
    expect(status.missingKinds, const <ProvisioningKind>[
      ProvisioningKind.bluetooth,
    ]);
  });

  test('servicio no pedido en los datos: unknown_kind', () async {
    final harness = await makeHarness();
    final requested = _success(
      await harness.a.requestProvisioning(
        deviceId: harness.identityB.deviceId,
        kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
      ),
    );
    final result = await harness.b.confirmRequest(
      provisioningId: requested.provisioningId,
      data: TrustProvisioningData(wifi: wifi(), bluetooth: bluetooth()),
    );
    expect(_error(result).code, TrustProvisioningErrorCodes.unknownKind);
  });

  test('firma de la respuesta alterada: signature_invalid', () async {
    final harness = await makeHarness();
    final id = await _requestAndConfirm(harness, wifi, bluetooth);
    harness.clientA.tamperResponseSignature = true;

    final result = await harness.a.provisioningStatus(id);
    expect(_error(result).code, TrustProvisioningErrorCodes.signatureInvalid);
  });

  test('digest de la respuesta alterado y refirmado: invalid', () async {
    final harness = await makeHarness();
    final id = await _requestAndConfirm(harness, wifi, bluetooth);
    final original = _response(await harness.b.responseFor(id));

    final digest = List<int>.of(original.requestDigest);
    digest[0] ^= 0xFF;
    final altered = _responseCopyWith(original, requestDigest: digest);
    harness.clientA.responseOverride = await _resignResponse(
      harness.identityServiceB,
      altered,
    );

    final result = await harness.a.provisioningStatus(id);
    expect(_error(result).code, TrustProvisioningErrorCodes.invalid);
  });

  test('responder distinto en la respuesta refirmada: invalid', () async {
    final harness = await makeHarness();
    final id = await _requestAndConfirm(harness, wifi, bluetooth);
    final original = _response(await harness.b.responseFor(id));

    final altered = _responseCopyWith(
      original,
      responderDeviceId: crypto.guidV4(),
    );
    harness.clientA.responseOverride = await _resignResponse(
      harness.identityServiceB,
      altered,
    );

    final result = await harness.a.provisioningStatus(id);
    expect(_error(result).code, TrustProvisioningErrorCodes.invalid);
  });

  test('MAC alterado y refirmado: decrypt_failed', () async {
    final harness = await makeHarness();
    final id = await _requestAndConfirm(harness, wifi, bluetooth);
    final original = _response(await harness.b.responseFor(id));

    final mac = List<int>.of(original.ciphertextMac!);
    mac[0] ^= 0xFF;
    final altered = _responseCopyWith(original, ciphertextMac: mac);
    harness.clientA.responseOverride = await _resignResponse(
      harness.identityServiceB,
      altered,
    );

    final result = await harness.a.provisioningStatus(id);
    expect(_error(result).code, TrustProvisioningErrorCodes.decryptFailed);
  });

  test('AAD alterado y refirmado: decrypt_failed', () async {
    final harness = await makeHarness();
    final id = await _requestAndConfirm(harness, wifi, bluetooth);
    final original = _response(await harness.b.responseFor(id));

    final altered = _responseCopyWith(
      original,
      providedKinds: const <ProvisioningKind>[ProvisioningKind.wifi],
      missingKinds: const <ProvisioningKind>[ProvisioningKind.bluetooth],
    );
    harness.clientA.responseOverride = await _resignResponse(
      harness.identityServiceB,
      altered,
    );

    final result = await harness.a.provisioningStatus(id);
    expect(_error(result).code, TrustProvisioningErrorCodes.decryptFailed);
  });

  test('el estado listo se retiene hasta acknowledge', () async {
    final harness = await makeHarness();
    final id = await _requestAndConfirm(harness, wifi, bluetooth);

    final first = _success(await harness.a.provisioningStatus(id));
    expect(first.state, ProvisioningState.ready);
    final second = _success(await harness.a.provisioningStatus(id));
    expect(second.state, ProvisioningState.ready);
    expect(second.data?.wifi?.psk, psk);

    _success(await harness.a.acknowledge(id));
    final gone = await harness.a.provisioningStatus(id);
    expect(_error(gone).code, TrustProvisioningErrorCodes.notFound);
  });

  test('confirmar dos veces devuelve la misma respuesta', () async {
    final harness = await makeHarness();
    final requested = _success(
      await harness.a.requestProvisioning(
        deviceId: harness.identityB.deviceId,
        kinds: const <ProvisioningKind>[ProvisioningKind.wifi],
      ),
    );
    final data = TrustProvisioningData(wifi: wifi());
    final first = _success(
      await harness.b.confirmRequest(
        provisioningId: requested.provisioningId,
        data: data,
      ),
    );
    final second = _success(
      await harness.b.confirmRequest(
        provisioningId: requested.provisioningId,
        data: data,
      ),
    );
    expect(second, first);
  });

  test('responseFor de un id desconocido es null', () async {
    final harness = await makeHarness();
    final response = _success(await harness.b.responseFor('missing'));
    expect(response, isNull);
  });

  test('kinds vacíos: empty', () async {
    final harness = await makeHarness();
    final result = await harness.a.requestProvisioning(
      deviceId: harness.identityB.deviceId,
      kinds: const <ProvisioningKind>[],
    );
    expect(_error(result).code, TrustProvisioningErrorCodes.empty);
  });
}

Future<String> _requestAndConfirm(
  _Harness harness,
  TrustProvisioningWifi Function() wifi,
  TrustProvisioningBluetooth Function() bluetooth,
) async {
  final requested = _success(
    await harness.a.requestProvisioning(
      deviceId: harness.identityB.deviceId,
      kinds: const <ProvisioningKind>[
        ProvisioningKind.wifi,
        ProvisioningKind.bluetooth,
      ],
    ),
  );
  _success(
    await harness.b.confirmRequest(
      provisioningId: requested.provisioningId,
      data: TrustProvisioningData(wifi: wifi(), bluetooth: bluetooth()),
    ),
  );
  return requested.provisioningId;
}

T _success<T>(Result<T> result) {
  expect(result, isA<Success<T>>());
  return (result as Success<T>).value;
}

AppError _error<T>(Result<T> result) {
  expect(result, isA<Failure<T>>());
  return (result as Failure<T>).error;
}

TrustProvisioningResponsePayload _response(
  Result<TrustProvisioningResponsePayload?> result,
) {
  final response = _success(result);
  expect(response, isNotNull);
  return response!;
}

TrustProvisioningRequestPayload _requestCopyWith(
  TrustProvisioningRequestPayload request, {
  String? provisioningId,
}) => TrustProvisioningRequestPayload(
  schemaVersion: request.schemaVersion,
  provisioningId: provisioningId ?? request.provisioningId,
  requesterDeviceId: request.requesterDeviceId,
  requesterName: request.requesterName,
  kinds: request.kinds,
  requesterEphemeralPublicKey: request.requesterEphemeralPublicKey,
  requesterNonce: request.requesterNonce,
  expiresAt: request.expiresAt,
  signature: request.signature,
);

TrustProvisioningResponsePayload _responseCopyWith(
  TrustProvisioningResponsePayload response, {
  String? provisioningId,
  String? responderDeviceId,
  List<int>? requestDigest,
  List<ProvisioningKind>? providedKinds,
  List<ProvisioningKind>? missingKinds,
  List<int>? ciphertextMac,
}) => TrustProvisioningResponsePayload(
  schemaVersion: response.schemaVersion,
  provisioningId: provisioningId ?? response.provisioningId,
  responderDeviceId: responderDeviceId ?? response.responderDeviceId,
  responderName: response.responderName,
  requestDigest: requestDigest ?? response.requestDigest,
  status: response.status,
  providedKinds: providedKinds ?? response.providedKinds,
  missingKinds: missingKinds ?? response.missingKinds,
  responderNonce: response.responderNonce,
  responderEphemeralPublicKey: response.responderEphemeralPublicKey,
  ciphertext: response.ciphertext,
  ciphertextNonce: response.ciphertextNonce,
  ciphertextMac: ciphertextMac ?? response.ciphertextMac,
  signature: response.signature,
);

Future<List<int>> _signRequest(
  ITrustedIdentityService identity,
  TrustProvisioningRequestPayload request,
) async {
  final output = await identity.sign(
    SignIdentityInput(
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.provisioningRequest,
        request.toUnsignedMap(),
      ),
    ),
  );
  return (output as SignIdentitySuccess).signature;
}

Future<TrustProvisioningResponsePayload> _resignResponse(
  ITrustedIdentityService identity,
  TrustProvisioningResponsePayload response,
) async {
  final output = await identity.sign(
    SignIdentityInput(
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.provisioningResponse,
        response.toUnsignedMap(),
      ),
    ),
  );
  return response.copyWith(
    signature: (output as SignIdentitySuccess).signature,
  );
}

final class _Clock {
  _Clock(this.now);

  DateTime now;
}

final class _Harness {
  _Harness({
    required this.identityA,
    required this.identityB,
    required this.identityServiceA,
    required this.identityServiceB,
    required this.a,
    required this.b,
    required this.repoA,
    required this.repoB,
    required this.clientA,
    required this.clientB,
    required this.loggerA,
    required this.loggerB,
    required this.eventsA,
    required this.eventsB,
    required this.clockA,
    required this.clockB,
  });

  final LocalIdentity identityA;
  final LocalIdentity identityB;
  final ITrustedIdentityService identityServiceA;
  final ITrustedIdentityService identityServiceB;
  final TrustProvisioningService a;
  final TrustProvisioningService b;
  final _FakeTrustedDevicesRepository repoA;
  final _FakeTrustedDevicesRepository repoB;
  final _LoopbackProvisioningPeerClient clientA;
  final _LoopbackProvisioningPeerClient clientB;
  final _RecordingLogger loggerA;
  final _RecordingLogger loggerB;
  final TrustEventBus eventsA;
  final TrustEventBus eventsB;
  final _Clock clockA;
  final _Clock clockB;
}

final class _LoopbackProvisioningPeerClient implements IProvisioningPeerClient {
  _LoopbackProvisioningPeerClient({required this.target});

  final TrustProvisioningService Function() target;

  bool tamperRequestSignature = false;
  bool tamperResponseSignature = false;
  TrustProvisioningResponsePayload? responseOverride;

  TrustProvisioningRequestPayload? lastRequest;
  TrustedEndpoint? lastEndpoint;
  int sendCount = 0;

  @override
  Future<Result<void>> sendRequest({
    required TrustedEndpoint endpoint,
    required TrustProvisioningRequestPayload request,
  }) async {
    sendCount++;
    lastEndpoint = endpoint;
    final payload = tamperRequestSignature ? _tamperRequest(request) : request;
    lastRequest = payload;
    final output = await target().receiveRequest(
      request: payload,
      transport: endpoint.transport,
    );
    if (output is Failure<ProvisioningPendingView>) {
      return Failure<void>(output.error);
    }
    return const Success<void>(null);
  }

  @override
  Future<Result<ProvisioningPeerStatus>> fetchStatus({
    required TrustedEndpoint endpoint,
    required String provisioningId,
  }) async {
    final output = await target().responseFor(provisioningId);
    if (output is Failure<TrustProvisioningResponsePayload?>) {
      return Failure<ProvisioningPeerStatus>(output.error);
    }
    var response = output.valueOrNull;
    if (response == null) {
      return const Success<ProvisioningPeerStatus>(
        ProvisioningPeerStatus.pending(),
      );
    }
    if (tamperResponseSignature) response = _tamperResponse(response);
    final override = responseOverride;
    if (override != null) response = override;
    return Success<ProvisioningPeerStatus>(
      ProvisioningPeerStatus.responded(response),
    );
  }

  static TrustProvisioningRequestPayload _tamperRequest(
    TrustProvisioningRequestPayload request,
  ) {
    final signature = request.signature;
    if (signature == null || signature.isEmpty) return request;
    final altered = List<int>.of(signature);
    altered[0] ^= 0xFF;
    return request.copyWith(signature: altered);
  }

  static TrustProvisioningResponsePayload _tamperResponse(
    TrustProvisioningResponsePayload response,
  ) {
    final signature = response.signature;
    if (signature == null || signature.isEmpty) return response;
    final altered = List<int>.of(signature);
    altered[0] ^= 0xFF;
    return response.copyWith(signature: altered);
  }
}

final class _FakeTrustedDevicesRepository implements ITrustedDevicesRepository {
  final Map<String, TrustedDevice> devices = <String, TrustedDevice>{};

  @override
  Future<Result<List<TrustedDevice>>> findAll(
    FindAllTrustedDevicesQuery query,
  ) async => Success<List<TrustedDevice>>(devices.values.toList());

  @override
  Future<Result<TrustedDevice?>> findByDeviceId(
    FindTrustedDeviceQuery query,
  ) async => Success<TrustedDevice?>(devices[query.deviceId]);

  @override
  Future<Result<bool>> save(SaveTrustedDeviceCommand command) async {
    devices[command.device.deviceId] = command.device;
    return const Success<bool>(true);
  }

  @override
  Future<Result<bool>> delete(DeleteTrustedDeviceCommand command) async {
    devices.remove(command.deviceId);
    return const Success<bool>(true);
  }
}

final class _FakeIdentityStore implements IIdentityStore {
  _FakeIdentityStore(this.identity);

  final LocalIdentity identity;

  @override
  Future<Result<LocalIdentity?>> read() async =>
      Success<LocalIdentity?>(identity);

  @override
  Future<Result<LocalIdentity>> createIfAbsent({required String name}) async =>
      const Failure<LocalIdentity>(InvalidOperation('identity_missing'));

  @override
  Future<Result<String?>> readRaw() async => const Success<String?>(null);
}

final class _RecordingLogger extends IAppLogger {
  final List<String> lines = <String>[];

  @override
  AppLogLevel get minLevel => AppLogLevel.debug;

  @override
  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const <String, Object?>{},
  }) {
    lines.add('$event|$message|$data');
  }

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}
}
