// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/integrations/storage/i_trusted_devices_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_operation_results.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_event_bus/trust_event_bus.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_devices_engine/trusted_devices_engine.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/nonce_store.dart';

void main() {
  const crypto = CryptoEngine();

  const endpointA = TrustedEndpoint(
    transport: PairingTransport.http,
    host: '192.0.2.10',
    port: 8765,
  );
  const endpointB = TrustedEndpoint(
    transport: PairingTransport.http,
    host: '192.0.2.20',
    port: 8765,
  );
  const endpointB2 = TrustedEndpoint(
    transport: PairingTransport.http,
    host: '192.0.2.21',
    port: 9000,
  );

  late DateTime clock;

  setUp(() {
    clock = DateTime.utc(2026, 5, 1, 12);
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

  TrustedIdentityService identityService(LocalIdentity identity) =>
      TrustedIdentityService(
        store: _FakeIdentityStore(existing: identity),
        crypto: crypto,
        name: identity.name,
      );

  PairingRegistry registry({
    required ITrustedIdentityService identity,
    IPairingTransport transport = const _NoopPairingTransport(),
  }) => PairingRegistry(
    identity: identity,
    crypto: crypto,
    nonces: NonceStore(now: () => clock),
    transport: transport,
    now: () => clock,
  );

  TrustedDevicesEngine buildEngine({
    required PairingRegistry registry,
    required ITrustedIdentityService identity,
    required _FakeTrustedDevicesStore store,
    required TrustEventBus events,
    ITrustPeerClient peerClient = const _UnsupportedTrustPeerClient(),
  }) => TrustedDevicesEngine(
    registry: registry,
    repository: TrustedDevicesRepository(store: store),
    identity: identity,
    crypto: crypto,
    nonces: NonceStore(now: () => clock),
    peerClient: peerClient,
    events: events,
    now: () => clock,
  );

  Future<_Harness> makeHarness() async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final identityA = identityService(localA);
    final identityB = identityService(localB);
    final storeA = _FakeTrustedDevicesStore();
    final storeB = _FakeTrustedDevicesStore();
    final eventsA = TrustEventBus(now: () => clock);
    final eventsB = TrustEventBus(now: () => clock);

    late final TrustedDevicesEngine engineA;
    late final TrustedDevicesEngine engineB;
    final peerA = _EngineLoopbackPeerClient(target: () => engineB);
    final peerB = _EngineLoopbackPeerClient(target: () => engineA);

    final registryB = registry(identity: identityB);
    engineB = buildEngine(
      registry: registryB,
      identity: identityB,
      store: storeB,
      events: eventsB,
      peerClient: peerB,
    );
    final loopback = _EngineLoopbackTransport(
      responder: engineB,
      responderEndpoints: <TrustedEndpoint>[endpointB],
    );
    final registryA = registry(identity: identityA, transport: loopback);
    engineA = buildEngine(
      registry: registryA,
      identity: identityA,
      store: storeA,
      events: eventsA,
      peerClient: peerA,
    );

    return _Harness(
      localA: localA,
      localB: localB,
      identityA: identityA,
      identityB: identityB,
      a: engineA,
      b: engineB,
      eventsA: eventsA,
      eventsB: eventsB,
      storeA: storeA,
      storeB: storeB,
      loopback: loopback,
      peerA: peerA,
      peerB: peerB,
    );
  }

  PairingSessionView successView(PairingSessionOutput output) {
    expect(output, isA<PairingSessionSuccess>());
    return (output as PairingSessionSuccess).view;
  }

  List<TrustedDevice> devices(Result<List<TrustedDevice>> result) {
    expect(result, isA<Success<List<TrustedDevice>>>());
    return (result as Success<List<TrustedDevice>>).value;
  }

  Future<PairingSessionView> startPairing(_Harness harness) async {
    final started = await harness.a.start(
      StartPairingInput(
        endpoint: endpointB,
        localEndpoints: <TrustedEndpoint>[endpointA],
      ),
    );
    return successView(started);
  }

  Future<void> confirmPairing(_Harness harness, PairingSessionView view) async {
    final initiator = await harness.a.confirm(
      LocalConfirmPairingInput(pairingId: view.pairingId, sas: view.sas),
    );
    expect(initiator, isA<PairingSessionSuccess>());
    final responder = await harness.b.confirm(
      LocalConfirmPairingInput(pairingId: view.pairingId, sas: view.sas),
    );
    expect(responder, isA<PairingSessionSuccess>());

    final refreshed = successView(
      await harness.a.refresh(PairingIdInput(pairingId: view.pairingId)),
    );
    expect(refreshed.phase, PairingPhase.confirmed);
  }

  test('pares both sides, persists the peer and emits paired once', () async {
    final harness = await makeHarness();
    final started = await startPairing(harness);

    expect(started.phase, PairingPhase.awaitingLocalConfirm);
    expect(started.peerDeviceId, harness.localB.deviceId);
    expect(started.peerName, 'node-b');
    expect(started.peerEndpoints, <TrustedEndpoint>[endpointB]);

    final firstA = successView(
      await harness.a.confirm(
        LocalConfirmPairingInput(
          pairingId: started.pairingId,
          sas: started.sas,
        ),
      ),
    );
    expect(firstA.phase, PairingPhase.awaitingRemoteConfirm);
    expect(devices(await harness.a.listDevices()), isEmpty);
    expect(harness.eventsA.since(null), isEmpty);

    final firstB = successView(
      await harness.b.confirm(
        LocalConfirmPairingInput(
          pairingId: started.pairingId,
          sas: started.sas,
        ),
      ),
    );
    expect(firstB.phase, PairingPhase.confirmed);

    final refreshed = successView(
      await harness.a.refresh(PairingIdInput(pairingId: started.pairingId)),
    );
    expect(refreshed.phase, PairingPhase.confirmed);

    final peerOfA = devices(await harness.a.listDevices());
    expect(peerOfA, hasLength(1));
    final deviceB = peerOfA.single;
    expect(deviceB.id, harness.localB.deviceId);
    expect(deviceB.deviceId, harness.localB.deviceId);
    expect(deviceB.label, 'node-b');
    expect(deviceB.fingerprint, crypto.sha256Hex(harness.localB.publicKey));
    expect(deviceB.transport, TrustTransport.http);
    expect(deviceB.publicKey, harness.localB.publicKey);
    expect(deviceB.endpoints, <TrustedEndpoint>[endpointB]);
    expect(deviceB.lastTransport, PairingTransport.http);
    expect(deviceB.address, endpointB.host);
    expect(deviceB.port, endpointB.port);
    expect(deviceB.pairedAt, clock);
    expect(deviceB.lastSeenAt, clock);
    expect(harness.storeA.documents.keys.toList(), [harness.localB.deviceId]);

    final peerOfB = devices(await harness.b.listDevices());
    expect(peerOfB, hasLength(1));
    final deviceA = peerOfB.single;
    expect(deviceA.deviceId, harness.localA.deviceId);
    expect(deviceA.label, 'node-a');
    expect(deviceA.fingerprint, crypto.sha256Hex(harness.localA.publicKey));
    expect(deviceA.publicKey, harness.localA.publicKey);
    expect(deviceA.endpoints, <TrustedEndpoint>[endpointA]);
    expect(deviceA.lastTransport, PairingTransport.http);
    expect(deviceA.address, endpointA.host);
    expect(deviceA.port, endpointA.port);

    void expectPairedOnce(
      TrustEventBus bus,
      String deviceId,
      String deviceName,
    ) {
      final events = bus.since(null);
      expect(events, hasLength(1));
      expect(events.single.kind, TrustEventKind.paired);
      expect(events.single.deviceId, deviceId);
      expect(events.single.deviceName, deviceName);
      expect(events.single.transport, PairingTransport.http);
      expect(events.single.message, TrustedDevicesEngine.pairedMessage);
    }

    expectPairedOnce(harness.eventsA, harness.localB.deviceId, 'node-b');
    expectPairedOnce(harness.eventsB, harness.localA.deviceId, 'node-a');

    final statusA = successView(
      await harness.a.status(PairingIdInput(pairingId: started.pairingId)),
    );
    final statusB = successView(
      await harness.b.status(PairingIdInput(pairingId: started.pairingId)),
    );
    expect(statusA.phase, PairingPhase.confirmed);
    expect(statusB.phase, PairingPhase.confirmed);
    expect(harness.eventsA.since(null), hasLength(1));
    expect(harness.eventsB.since(null), hasLength(1));
  });

  test('getIdentity and listDevices expose the local state', () async {
    final harness = await makeHarness();

    final identity = await harness.a.getIdentity();
    expect(identity, isA<Success<PublicIdentity>>());
    final value = (identity as Success<PublicIdentity>).value;
    expect(value.deviceId, harness.localA.deviceId);
    expect(value.name, 'node-a');
    expect(value.publicKey, harness.localA.publicKey);
    expect(value.fingerprint, crypto.sha256Hex(harness.localA.publicKey));

    expect(devices(await harness.a.listDevices()), isEmpty);
  });

  test('pending lists the responder session', () async {
    final harness = await makeHarness();
    final started = await startPairing(harness);

    final pendingB = await harness.b.pending();
    expect(pendingB, isA<PendingPairingsSuccess>());
    final sessions = (pendingB as PendingPairingsSuccess).sessions;
    expect(sessions, hasLength(1));
    expect(sessions.single.pairingId, started.pairingId);
    expect(sessions.single.role, PairingRole.responder);
    expect(sessions.single.phase, PairingPhase.awaitingLocalConfirm);
    expect(sessions.single.peerDeviceId, harness.localA.deviceId);

    final pendingA = await harness.a.pending();
    expect(pendingA, isA<PendingPairingsSuccess>());
    expect(
      (pendingA as PendingPairingsSuccess).sessions.single.role,
      PairingRole.initiator,
    );
  });

  test('re-pairing updates endpoints and keeps pairedAt', () async {
    final harness = await makeHarness();
    final first = await startPairing(harness);
    await confirmPairing(harness, first);

    final firstDevice = devices(await harness.a.listDevices()).single;
    final firstPairedAt = firstDevice.pairedAt;

    clock = clock.add(const Duration(hours: 1));
    harness.loopback.responderEndpoints = <TrustedEndpoint>[endpointB2];

    final second = await startPairing(harness);
    expect(second.pairingId, isNot(first.pairingId));
    await confirmPairing(harness, second);

    final updated = devices(await harness.a.listDevices());
    expect(updated, hasLength(1));
    expect(updated.single.deviceId, harness.localB.deviceId);
    expect(updated.single.pairedAt, firstPairedAt);
    expect(updated.single.lastSeenAt, clock);
    // El host usado por el operador para iniciar el pareo queda primero como
    // endpoint directo, seguido de los que anunció el accept.
    expect(updated.single.endpoints, <TrustedEndpoint>[endpointB, endpointB2]);
    expect(updated.single.address, endpointB.host);
    expect(updated.single.port, endpointB.port);

    // Un evento `paired` por sesión de pareo, sin duplicados por status.
    expect(harness.eventsA.since(null), hasLength(2));
    expect(harness.eventsB.since(null), hasLength(2));
  });

  test('a failed save returns the error and can be retried once', () async {
    final harness = await makeHarness();
    final started = await startPairing(harness);
    await harness.a.confirm(
      LocalConfirmPairingInput(pairingId: started.pairingId, sas: started.sas),
    );

    harness.storeB.writeError = StateError('boom');
    final failed = await harness.b.confirm(
      LocalConfirmPairingInput(pairingId: started.pairingId, sas: started.sas),
    );

    expect(failed, isA<PairingSessionFailed>());
    final error = (failed as PairingSessionFailed).error;
    expect(error, isA<CouldNotExecute>());
    expect(error.code, 'trusted_devices_save_failed');
    expect(harness.eventsB.since(null), isEmpty);
    expect(devices(await harness.b.listDevices()), isEmpty);

    harness.storeB.writeError = null;
    final retried = successView(
      await harness.b.status(PairingIdInput(pairingId: started.pairingId)),
    );
    expect(retried.phase, PairingPhase.confirmed);
    expect(devices(await harness.b.listDevices()), hasLength(1));
    expect(harness.eventsB.since(null), hasLength(1));

    await harness.b.status(PairingIdInput(pairingId: started.pairingId));
    expect(harness.eventsB.since(null), hasLength(1));
  });

  test('eventsSince respects the cursor', () async {
    final harness = await makeHarness();
    final started = await startPairing(harness);
    await confirmPairing(harness, started);

    final events = harness.a.eventsSince(null);
    expect(events, hasLength(1));
    expect(harness.a.eventsSince(0), hasLength(1));
    expect(harness.a.eventsSince(events.single.id - 1), hasLength(1));
    expect(harness.a.eventsSince(events.single.id), isEmpty);
  });

  test('ping and unpair unknown devices fail with not found', () async {
    final harness = await makeHarness();

    final ping = await harness.a.ping(harness.localB.deviceId);
    expect(ping, isA<Failure<TrustPingResult>>());
    expect(
      (ping as Failure<TrustPingResult>).error.code,
      'trusted_device_not_found',
    );

    final unpair = await harness.a.unpair(harness.localB.deviceId);
    expect(unpair, isA<Failure<TrustUnpairResult>>());
    expect(
      (unpair as Failure<TrustUnpairResult>).error.code,
      'trusted_device_not_found',
    );
  });

  test('ping B updates both sides and emits the four events', () async {
    final harness = await makeHarness();
    await confirmPairing(harness, await startPairing(harness));

    final pairedAt = devices(await harness.a.listDevices()).single.pairedAt;
    clock = clock.add(const Duration(minutes: 5));

    final result = await harness.a.ping(harness.localB.deviceId);
    expect(result, isA<Success<TrustPingResult>>());
    final ping = (result as Success<TrustPingResult>).value;
    expect(ping.pingId, isNotEmpty);
    expect(ping.pong.pingId, ping.pingId);
    expect(ping.pong.responderDeviceId, harness.localB.deviceId);
    expect(ping.pong.transport, PairingTransport.http);
    expect(ping.latency, isA<Duration>());

    final peerOfA = devices(await harness.a.listDevices()).single;
    expect(peerOfA.lastSeenAt, clock);
    expect(peerOfA.lastTransport, PairingTransport.http);
    expect(peerOfA.pairedAt, pairedAt);
    expect(ping.device, peerOfA);

    final peerOfB = devices(await harness.b.listDevices()).single;
    expect(peerOfB.lastSeenAt, clock);
    expect(peerOfB.lastTransport, PairingTransport.http);

    expect(_kinds(harness.eventsA), [
      TrustEventKind.paired,
      TrustEventKind.pingSent,
      TrustEventKind.pongReceived,
    ]);
    expect(_kinds(harness.eventsB), [
      TrustEventKind.paired,
      TrustEventKind.pingReceived,
      TrustEventKind.pongSent,
    ]);

    for (final event in harness.eventsA.since(null).skip(1)) {
      expect(event.transport, PairingTransport.http);
    }
    for (final event in harness.eventsB.since(null).skip(1)) {
      expect(event.transport, PairingTransport.http);
    }
    expect(
      harness.eventsA.since(null).last.message,
      TrustedDevicesEngine.pongMessage,
    );
    expect(
      harness.eventsB.since(null).last.message,
      TrustedDevicesEngine.pongSentMessage,
    );
  });

  test('ping A from B follows the same flow in reverse', () async {
    final harness = await makeHarness();
    await confirmPairing(harness, await startPairing(harness));

    final result = await harness.b.ping(harness.localA.deviceId);
    expect(result, isA<Success<TrustPingResult>>());
    final ping = (result as Success<TrustPingResult>).value;
    expect(ping.pong.responderDeviceId, harness.localA.deviceId);
    expect(ping.device.deviceId, harness.localA.deviceId);

    expect(_kinds(harness.eventsB), [
      TrustEventKind.paired,
      TrustEventKind.pingSent,
      TrustEventKind.pongReceived,
    ]);
    expect(_kinds(harness.eventsA), [
      TrustEventKind.paired,
      TrustEventKind.pingReceived,
      TrustEventKind.pongSent,
    ]);
    for (final event in harness.eventsA.since(null).skip(1)) {
      expect(event.transport, PairingTransport.http);
    }
    for (final event in harness.eventsB.since(null).skip(1)) {
      expect(event.transport, PairingTransport.http);
    }
  });

  test('receivePing rejects unknown senders and replayed nonces', () async {
    final harness = await makeHarness();
    await confirmPairing(harness, await startPairing(harness));

    final unknownResult = await harness.b.receivePing(
      TrustPingPayload(
        pingId: 'ping-unknown',
        senderDeviceId: 'unknown-device',
        senderName: 'unknown',
        senderNonce: crypto.randomBytes(32),
        transport: PairingTransport.http,
      ),
    );
    expect(unknownResult, isA<Failure<TrustPongPayload>>());
    expect((unknownResult as Failure<TrustPongPayload>).error, isA<NotFound>());
    expect(unknownResult.error.code, 'trusted_device_not_found');
    expect(harness.eventsB.since(null), hasLength(1));

    final pinged = await harness.a.ping(harness.localB.deviceId);
    expect(pinged, isA<Success<TrustPingResult>>());
    final signed = harness.peerA.lastPing;
    expect(signed, isNotNull);
    final eventsBeforeReplay = harness.eventsB.since(null).length;

    final replay = await harness.b.receivePing(signed!);
    expect(replay, isA<Failure<TrustPongPayload>>());
    expect(
      (replay as Failure<TrustPongPayload>).error.code,
      'trusted_ping_replay',
    );
    expect(harness.eventsB.since(null), hasLength(eventsBeforeReplay));
  });

  test('a tampered pong fails and leaves the device untouched', () async {
    final harness = await makeHarness();
    await confirmPairing(harness, await startPairing(harness));

    final before = devices(await harness.a.listDevices()).single;
    clock = clock.add(const Duration(minutes: 1));
    harness.peerA.tamperPong = true;

    final result = await harness.a.ping(harness.localB.deviceId);
    expect(result, isA<Failure<TrustPingResult>>());
    expect(
      (result as Failure<TrustPingResult>).error.code,
      'trusted_pong_invalid',
    );

    final after = devices(await harness.a.listDevices()).single;
    expect(after.lastSeenAt, before.lastSeenAt);
    expect(after.lastTransport, before.lastTransport);
    // `pingSent` solo se publica cuando el pong valida; un pong adulterado
    // deja únicamente el error.
    expect(_kinds(harness.eventsA), [
      TrustEventKind.paired,
      TrustEventKind.error,
    ]);
    expect(
      harness.eventsA.since(null).last.message,
      TrustedDevicesEngine.pongInvalidMessage,
    );
  });

  test('unpair deletes both sides and notifies the peer', () async {
    final harness = await makeHarness();
    await confirmPairing(harness, await startPairing(harness));

    final result = await harness.a.unpair(harness.localB.deviceId);
    expect(result, isA<Success<TrustUnpairResult>>());
    final unpair = (result as Success<TrustUnpairResult>).value;
    expect(unpair.deviceId, harness.localB.deviceId);
    expect(unpair.peerNotified, isTrue);

    expect(devices(await harness.a.listDevices()), isEmpty);
    expect(devices(await harness.b.listDevices()), isEmpty);
    expect(harness.storeA.documents, isEmpty);
    expect(harness.storeB.documents, isEmpty);

    expect(_kinds(harness.eventsA), [
      TrustEventKind.paired,
      TrustEventKind.unpaired,
    ]);
    expect(_kinds(harness.eventsB), [
      TrustEventKind.paired,
      TrustEventKind.unpaired,
    ]);
    expect(
      harness.eventsA.since(null).last.message,
      TrustedDevicesEngine.unpairedMessage,
    );
    expect(
      harness.eventsB.since(null).last.message,
      TrustedDevicesEngine.peerUnpairedMessage,
    );
    expect(harness.eventsA.since(null).last.transport, PairingTransport.http);
    expect(harness.eventsB.since(null).last.transport, PairingTransport.http);

    final later = await harness.b.ping(harness.localA.deviceId);
    expect(later, isA<Failure<TrustPingResult>>());
    expect(
      (later as Failure<TrustPingResult>).error.code,
      'trusted_device_not_found',
    );
  });

  test('receiveUnpair rejects a wrong target and unknown senders', () async {
    final harness = await makeHarness();
    await confirmPairing(harness, await startPairing(harness));

    final wrongTarget = await _signUnpair(
      crypto: crypto,
      identity: harness.identityA,
      senderDeviceId: harness.localA.deviceId,
      senderName: harness.localA.name,
      targetDeviceId: 'other-device',
    );
    final mismatch = await harness.b.receiveUnpair(wrongTarget);
    expect(mismatch, isA<Failure<bool>>());
    expect(
      (mismatch as Failure<bool>).error.code,
      'trusted_unpair_target_mismatch',
    );

    final unknown = await harness.b.receiveUnpair(
      TrustUnpairPayload(
        unpairId: 'unpair-unknown',
        senderDeviceId: 'unknown-device',
        senderName: 'unknown',
        targetDeviceId: harness.localB.deviceId,
        senderNonce: crypto.randomBytes(32),
      ),
    );
    expect(unknown, isA<Failure<bool>>());
    expect((unknown as Failure<bool>).error, isA<NotFound>());
    expect(unknown.error.code, 'trusted_device_not_found');

    expect(devices(await harness.b.listDevices()), hasLength(1));
  });

  test('ping fails when the device has no endpoint', () async {
    final harness = await makeHarness();
    final lonely = TrustedDevice(
      id: 'lonely',
      deviceId: 'lonely',
      label: 'lonely',
      fingerprint: crypto.sha256Hex(harness.localB.publicKey),
      transport: TrustTransport.http,
      pairedAt: clock,
      lastSeenAt: clock,
    );
    harness.storeA.documents[lonely.deviceId] = lonely.toMap();

    final result = await harness.a.ping(lonely.deviceId);
    expect(result, isA<Failure<TrustPingResult>>());
    expect(
      (result as Failure<TrustPingResult>).error.code,
      'trusted_endpoint_missing',
    );
  });

  test(
    'ping falls back to the next endpoint if the first is unreachable',
    () async {
      final harness = await makeHarness();
      await confirmPairing(harness, await startPairing(harness));

      final original = devices(await harness.a.listDevices()).single;
      final updated = TrustedDevice(
        id: original.id,
        deviceId: original.deviceId,
        label: original.label,
        fingerprint: original.fingerprint,
        transport: original.transport,
        pairedAt: original.pairedAt,
        lastSeenAt: original.lastSeenAt,
        address: original.address,
        port: original.port,
        publicKey: original.publicKey,
        endpoints: <TrustedEndpoint>[endpointB, endpointB2],
        lastTransport: PairingTransport.bt,
      );
      harness.storeA.documents[updated.deviceId] = updated.toMap();
      harness.peerA.unreachableHosts = <String>{endpointB.host};

      clock = clock.add(const Duration(minutes: 2));
      final result = await harness.a.ping(harness.localB.deviceId);

      expect(result, isA<Success<TrustPingResult>>());
      final ping = (result as Success<TrustPingResult>).value;
      expect(harness.peerA.lastPingEndpoint, endpointB2);
      expect(ping.device.lastTransport, PairingTransport.http);
      expect(ping.device.lastSeenAt, clock);

      // Un solo `pingSent`, con el transporte que respondió.
      expect(
        _kinds(harness.eventsA)
            .where((kind) => kind == TrustEventKind.pingSent),
        hasLength(1),
      );
      expect(_kinds(harness.eventsA), [
        TrustEventKind.paired,
        TrustEventKind.pingSent,
        TrustEventKind.pongReceived,
      ]);
    },
  );

  test(
    'ping usa primero la dirección de pareo y no encadena doce timeouts',
    () async {
      final harness = await makeHarness();
      await confirmPairing(harness, await startPairing(harness));

      final original = devices(await harness.a.listDevices()).single;
      final unreachable = <TrustedEndpoint>[
        for (var i = 0; i < 12; i++)
          TrustedEndpoint(
            transport: PairingTransport.http,
            host: '172.17.0.${i + 1}',
            port: 8765,
            priority: i,
          ),
      ];
      final updated = TrustedDevice(
        id: original.id,
        deviceId: original.deviceId,
        label: original.label,
        fingerprint: original.fingerprint,
        transport: TrustTransport.http,
        pairedAt: original.pairedAt,
        lastSeenAt: original.lastSeenAt,
        address: '192.0.2.99',
        port: 8765,
        publicKey: original.publicKey,
        endpoints: unreachable,
        lastTransport: PairingTransport.http,
      );
      harness.storeA.documents[updated.deviceId] = updated.toMap();
      harness.peerA.unreachableHosts = <String>{
        for (final endpoint in unreachable) endpoint.host,
      };

      final result = await harness.a.ping(harness.localB.deviceId);

      expect(result, isA<Success<TrustPingResult>>());
      expect(harness.peerA.attemptedPingEndpoints, hasLength(1));
      expect(harness.peerA.attemptedPingEndpoints.single.host, '192.0.2.99');
    },
  );

  test('un ping HTTP explícito no intenta Bluetooth', () async {
    final harness = await makeHarness();
    await confirmPairing(harness, await startPairing(harness));

    final original = devices(await harness.a.listDevices()).single;
    const btEndpoint = TrustedEndpoint(
      transport: PairingTransport.bt,
      host: 'AA:BB:CC:DD:EE:FF',
    );
    final updated = TrustedDevice(
      id: original.id,
      deviceId: original.deviceId,
      label: original.label,
      fingerprint: original.fingerprint,
      transport: TrustTransport.http,
      pairedAt: original.pairedAt,
      lastSeenAt: original.lastSeenAt,
      address: '192.0.2.98',
      port: 8765,
      publicKey: original.publicKey,
      endpoints: <TrustedEndpoint>[btEndpoint, endpointB2],
      lastTransport: PairingTransport.bt,
    );
    harness.storeA.documents[updated.deviceId] = updated.toMap();

    final result = await harness.a.ping(
      harness.localB.deviceId,
      transport: PairingTransport.http,
    );

    expect(result, isA<Success<TrustPingResult>>());
    expect(
      harness.peerA.attemptedPingEndpoints.where(
        (endpoint) => endpoint.transport == PairingTransport.bt,
      ),
      isEmpty,
    );
  });

  test(
    'unpair intenta HTTP cuando el último transporte era Bluetooth',
    () async {
      final harness = await makeHarness();
      await confirmPairing(harness, await startPairing(harness));

      final original = devices(await harness.a.listDevices()).single;
      const btEndpoint = TrustedEndpoint(
        transport: PairingTransport.bt,
        host: 'AA:BB:CC:DD:EE:FF',
      );
      final updated = TrustedDevice(
        id: original.id,
        deviceId: original.deviceId,
        label: original.label,
        fingerprint: original.fingerprint,
        transport: TrustTransport.http,
        pairedAt: original.pairedAt,
        lastSeenAt: original.lastSeenAt,
        address: '192.0.2.97',
        port: 8765,
        publicKey: original.publicKey,
        endpoints: <TrustedEndpoint>[btEndpoint, endpointB2],
        lastTransport: PairingTransport.bt,
      );
      harness.storeA.documents[updated.deviceId] = updated.toMap();
      harness.peerA.unreachableHosts = <String>{btEndpoint.host};

      final result = await harness.a.unpair(harness.localB.deviceId);

      expect(result, isA<Success<TrustUnpairResult>>());
      expect((result as Success<TrustUnpairResult>).value.peerNotified, isTrue);
      expect(
        harness.peerA.lastUnpairEndpoint?.transport,
        PairingTransport.http,
      );
    },
  );

  test(
    'unpair notifies the peer through a reachable fallback endpoint',
    () async {
      final harness = await makeHarness();
      await confirmPairing(harness, await startPairing(harness));

      final original = devices(await harness.a.listDevices()).single;
      final updated = TrustedDevice(
        id: original.id,
        deviceId: original.deviceId,
        label: original.label,
        fingerprint: original.fingerprint,
        transport: original.transport,
        pairedAt: original.pairedAt,
        lastSeenAt: original.lastSeenAt,
        address: original.address,
        port: original.port,
        publicKey: original.publicKey,
        endpoints: <TrustedEndpoint>[endpointB, endpointB2],
        lastTransport: PairingTransport.http,
      );
      harness.storeA.documents[updated.deviceId] = updated.toMap();
      harness.peerA.unreachableHosts = <String>{endpointB.host};

      final result = await harness.a.unpair(harness.localB.deviceId);

      expect(result, isA<Success<TrustUnpairResult>>());
      expect((result as Success<TrustUnpairResult>).value.peerNotified, isTrue);
      expect(harness.peerA.lastUnpairEndpoint, endpointB2);
      expect(devices(await harness.a.listDevices()), isEmpty);
      expect(harness.storeA.documents, isEmpty);
      expect(harness.storeB.documents, isEmpty);
    },
  );
}

List<TrustEventKind> _kinds(TrustEventBus bus) => [
  for (final event in bus.since(null)) event.kind,
];

Future<TrustUnpairPayload> _signUnpair({
  required CryptoEngine crypto,
  required ITrustedIdentityService identity,
  required String senderDeviceId,
  required String senderName,
  required String targetDeviceId,
}) async {
  final unsigned = TrustUnpairPayload(
    unpairId: crypto.guidV4(),
    senderDeviceId: senderDeviceId,
    senderName: senderName,
    targetDeviceId: targetDeviceId,
    senderNonce: crypto.randomBytes(32),
  );
  final output = await identity.sign(
    SignIdentityInput(
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.unpair,
        unsigned.toUnsignedMap(),
      ),
    ),
  );
  final signature = (output as SignIdentitySuccess).signature;
  return unsigned.copyWith(signature: signature);
}

final class _Harness {
  _Harness({
    required this.localA,
    required this.localB,
    required this.identityA,
    required this.identityB,
    required this.a,
    required this.b,
    required this.eventsA,
    required this.eventsB,
    required this.storeA,
    required this.storeB,
    required this.loopback,
    required this.peerA,
    required this.peerB,
  });

  final LocalIdentity localA;
  final LocalIdentity localB;
  final ITrustedIdentityService identityA;
  final ITrustedIdentityService identityB;
  final TrustedDevicesEngine a;
  final TrustedDevicesEngine b;
  final TrustEventBus eventsA;
  final TrustEventBus eventsB;
  final _FakeTrustedDevicesStore storeA;
  final _FakeTrustedDevicesStore storeB;
  final _EngineLoopbackTransport loopback;
  final _EngineLoopbackPeerClient peerA;
  final _EngineLoopbackPeerClient peerB;
}

/// Cliente de ping/unpair en memoria que entrega el sobre al engine del par.
final class _EngineLoopbackPeerClient implements ITrustPeerClient {
  _EngineLoopbackPeerClient({required this.target});

  final TrustedDevicesEngine Function() target;

  /// Altera la firma del `pong` para probar el rechazo del emisor.
  bool tamperPong = false;

  /// Hosts que simulan un endpoint sin ruta: fallan como transporte.
  Set<String> unreachableHosts = <String>{};

  TrustPingPayload? lastPing;
  TrustUnpairPayload? lastUnpair;
  TrustedEndpoint? lastPingEndpoint;
  TrustedEndpoint? lastUnpairEndpoint;

  /// Todos los endpoints probados, en orden, para verificar selección y tope.
  final List<TrustedEndpoint> attemptedPingEndpoints = <TrustedEndpoint>[];
  final List<TrustedEndpoint> attemptedUnpairEndpoints = <TrustedEndpoint>[];

  @override
  Future<Result<TrustPongPayload>> sendPing({
    required TrustedEndpoint endpoint,
    required TrustPingPayload ping,
  }) async {
    lastPing = ping;
    lastPingEndpoint = endpoint;
    attemptedPingEndpoints.add(endpoint);
    if (unreachableHosts.contains(endpoint.host)) {
      return const Failure<TrustPongPayload>(
        CouldNotExecute('trust_http_unreachable'),
      );
    }
    final output = await target().receivePing(ping);
    if (output is Failure<TrustPongPayload>) return output;
    final pong = (output as Success<TrustPongPayload>).value;
    return Success<TrustPongPayload>(tamperPong ? _tamper(pong) : pong);
  }

  @override
  Future<Result<bool>> sendUnpair({
    required TrustedEndpoint endpoint,
    required TrustUnpairPayload unpair,
  }) async {
    lastUnpair = unpair;
    lastUnpairEndpoint = endpoint;
    attemptedUnpairEndpoints.add(endpoint);
    if (unreachableHosts.contains(endpoint.host)) {
      return const Failure<bool>(CouldNotExecute('trust_http_unreachable'));
    }
    return target().receiveUnpair(unpair);
  }

  TrustPongPayload _tamper(TrustPongPayload pong) {
    final signature = pong.signature;
    if (signature == null || signature.isEmpty) return pong;
    final altered = List<int>.of(signature);
    altered[0] = altered[0] ^ 0xFF;
    return pong.copyWith(signature: altered);
  }
}

/// Transporte de pareo que entrega los sobres a la fachada del peer.
final class _EngineLoopbackTransport implements IPairingTransport {
  _EngineLoopbackTransport({
    required this.responder,
    required List<TrustedEndpoint> responderEndpoints,
  }) : responderEndpoints = List<TrustedEndpoint>.unmodifiable(
         responderEndpoints,
       );

  final TrustedDevicesEngine responder;
  List<TrustedEndpoint> responderEndpoints;

  int confirmCalls = 0;
  PairingConfirmPayload? lastConfirm;

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) async {
    final output = await responder.receiveRequest(
      ReceivePairingRequestInput(
        payload: request,
        rawBytes: PairingPayloadCodec.encodeRequest(request),
        responderEndpoints: responderEndpoints,
      ),
    );
    return switch (output) {
      ReceivePairingRequestFailed(:final error) =>
        Failure<PairingAcceptPayload>(error),
      ReceivePairingRequestSuccess(:final accept) =>
        Success<PairingAcceptPayload>(accept),
    };
  }

  @override
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  }) async {
    confirmCalls++;
    lastConfirm = confirm;
    final output = await responder.receiveConfirm(
      ReceivePairingConfirmInput(payload: confirm),
    );
    return switch (output) {
      PairingConfirmFailed(:final error) => Failure<PairingConfirmPayload?>(
        error,
      ),
      PairingConfirmSuccess(:final localConfirmPayload) =>
        Success<PairingConfirmPayload?>(localConfirmPayload),
    };
  }
}

/// Transporte que no debería usarse: el pareo lo reemplaza el loopback.
final class _NoopPairingTransport implements IPairingTransport {
  const _NoopPairingTransport();

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) => Future<Result<PairingAcceptPayload>>.value(
    const Failure<PairingAcceptPayload>(
      CouldNotExecute('pairing_transport_unsupported'),
    ),
  );

  @override
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  }) => Future<Result<PairingConfirmPayload?>>.value(
    const Failure<PairingConfirmPayload?>(
      CouldNotExecute('pairing_transport_unsupported'),
    ),
  );
}

/// Cliente de ping/unpair pendiente: estos tests no lo ejercen.
final class _UnsupportedTrustPeerClient implements ITrustPeerClient {
  const _UnsupportedTrustPeerClient();

  @override
  Future<Result<TrustPongPayload>> sendPing({
    required TrustedEndpoint endpoint,
    required TrustPingPayload ping,
  }) async =>
      const Failure<TrustPongPayload>(CouldNotExecute('trust_not_implemented'));

  @override
  Future<Result<bool>> sendUnpair({
    required TrustedEndpoint endpoint,
    required TrustUnpairPayload unpair,
  }) async => const Failure<bool>(CouldNotExecute('trust_not_implemented'));
}

final class _FakeTrustedDevicesStore implements ITrustedDevicesStore {
  final Map<String, Map<String, dynamic>> documents = {};
  Object? writeError;

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    if (writeError != null) throw writeError!;
    documents[key] = Map<String, dynamic>.of(value);
  }

  @override
  Future<Map<String, dynamic>?> read(String key) async {
    final document = documents[key];
    return document == null ? null : Map<String, dynamic>.of(document);
  }

  @override
  Future<List<Map<String, dynamic>>> readAll() async => [
    for (final document in documents.values) Map.of(document),
  ];

  @override
  Future<void> delete(String key) async {
    documents.remove(key);
  }
}

final class _FakeIdentityStore implements IIdentityStore {
  _FakeIdentityStore({this.existing});

  final LocalIdentity? existing;

  @override
  Future<Result<LocalIdentity?>> read() async =>
      Success<LocalIdentity?>(existing);

  @override
  Future<Result<LocalIdentity>> createIfAbsent({required String name}) async =>
      const Failure<LocalIdentity>(InvalidOperation('identity_missing'));

  @override
  Future<Result<String?>> readRaw() async => const Success<String?>(null);
}
