// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/unsupported_pairing_transport.dart';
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
  const endpointBt = TrustedEndpoint(
    transport: PairingTransport.bt,
    host: 'AA:BB:CC:DD:EE:FF',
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
    IPairingTransport transport = const UnsupportedPairingTransport(),
    int maxPending = 5,
    int maxAttemptsPerMinute = 10,
    Duration sessionTtl = const Duration(minutes: 10),
  }) => PairingRegistry(
    identity: identity,
    crypto: crypto,
    nonces: NonceStore(now: () => clock),
    transport: transport,
    now: () => clock,
    sessionTtl: sessionTtl,
    maxPending: maxPending,
    maxAttemptsPerMinute: maxAttemptsPerMinute,
  );

  Future<PairingRequestPayload> signedRequest({
    required ITrustedIdentityService identity,
    required LocalIdentity local,
    required String pairingId,
    List<int>? nonce,
    TrustedEndpoint? endpoint,
  }) async {
    final target = endpoint ?? endpointA;
    final unsigned = PairingRequestPayload(
      pairingId: pairingId,
      transport: target.transport,
      initiatorDeviceId: local.deviceId,
      initiatorName: local.name,
      initiatorPublicKey: local.publicKey,
      initiatorNonce: nonce ?? crypto.randomBytes(32),
      initiatorEndpoints: <TrustedEndpoint>[target],
    );
    final signed = await identity.sign(
      SignIdentityInput(
        message: PairingPayloadCodec.requestSigningBytes(unsigned),
      ),
    );
    if (signed is! SignIdentitySuccess) {
      throw StateError('test identity could not sign');
    }
    return unsigned.copyWith(signature: signed.signature);
  }

  PairingSessionView successView(PairingSessionOutput output) {
    expect(output, isA<PairingSessionSuccess>());
    return (output as PairingSessionSuccess).view;
  }

  test(
    'start completes the request/accept exchange and derives the SAS',
    () async {
      final localA = await makeIdentity('node-a');
      final localB = await makeIdentity('node-b');
      final serviceA = identityService(localA);
      final serviceB = identityService(localB);

      final responder = registry(identity: serviceB);
      final loopback = _LoopbackPairingTransport(
        responder: responder,
        responderIdentity: serviceB,
        responderEndpoints: <TrustedEndpoint>[endpointB],
      );
      final initiator = registry(identity: serviceA, transport: loopback);

      final started = await initiator.start(
        StartPairingInput(
          endpoint: endpointB,
          localEndpoints: <TrustedEndpoint>[endpointA],
        ),
      );
      final view = successView(started);

      expect(view.phase, PairingPhase.awaitingLocalConfirm);
      expect(view.role, PairingRole.initiator);
      expect(view.transport, PairingTransport.http);
      expect(view.localDeviceId, localA.deviceId);
      expect(view.localName, 'node-a');
      expect(view.localFingerprint, crypto.sha256Hex(localA.publicKey));
      expect(view.peerDeviceId, localB.deviceId);
      expect(view.peerName, 'node-b');
      expect(view.peerFingerprint, crypto.sha256Hex(localB.publicKey));
      expect(view.peerEndpoints, <TrustedEndpoint>[endpointB]);
      expect(view.sas, matches(RegExp(r'^\d{6}$')));
      expect(view.localConfirmed, isFalse);
      expect(view.remoteConfirmed, isFalse);
      expect(view.lastError, isNull);

      final responded = await responder.status(
        PairingIdInput(pairingId: view.pairingId),
      );
      final responderView = successView(responded);

      expect(responderView.phase, PairingPhase.awaitingLocalConfirm);
      expect(responderView.role, PairingRole.responder);
      expect(responderView.peerDeviceId, localA.deviceId);
      expect(responderView.peerName, 'node-a');
      expect(responderView.peerFingerprint, crypto.sha256Hex(localA.publicKey));
      expect(responderView.peerEndpoints, <TrustedEndpoint>[endpointA]);
      expect(responderView.sas, view.sas);
    },
  );

  test('start keeps the request endpoint alongside the accept endpoints', () async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceA = identityService(localA);
    final serviceB = identityService(localB);

    final responder = registry(identity: serviceB);
    final loopback = _LoopbackPairingTransport(
      responder: responder,
      responderIdentity: serviceB,
      responderEndpoints: <TrustedEndpoint>[endpointB],
    );
    final initiator = registry(identity: serviceA, transport: loopback);

    final started = await initiator.start(
      StartPairingInput(
        endpoint: endpointBt,
        localEndpoints: <TrustedEndpoint>[endpointA],
      ),
    );
    final view = successView(started);

    expect(view.transport, PairingTransport.bt);
    // El pareo salió por BT: la MAC se conserva aunque el accept anuncie HTTP.
    expect(view.peerEndpoints, <TrustedEndpoint>[endpointB, endpointBt]);
  });

  test(
    'a tampered SAS is rejected and no initiator session is stored',
    () async {
      final localA = await makeIdentity('node-a');
      final localB = await makeIdentity('node-b');
      final serviceA = identityService(localA);
      final serviceB = identityService(localB);

      final responder = registry(identity: serviceB);
      final loopback = _LoopbackPairingTransport(
        responder: responder,
        responderIdentity: serviceB,
        responderEndpoints: <TrustedEndpoint>[endpointB],
        tamper: _Tamper.sas,
      );
      final initiator = registry(identity: serviceA, transport: loopback);

      final started = await initiator.start(
        StartPairingInput(
          endpoint: endpointB,
          localEndpoints: <TrustedEndpoint>[endpointA],
        ),
      );

      expect(started, isA<PairingSessionFailed>());
      expect(
        (started as PairingSessionFailed).error.code,
        PairingRegistry.acceptInvalidCode,
      );

      final pairingId = loopback.lastRequest!.pairingId;
      final status = await initiator.status(
        PairingIdInput(pairingId: pairingId),
      );
      expect(status, isA<PairingSessionFailed>());
      expect(
        (status as PairingSessionFailed).error.code,
        PairingRegistry.notFoundCode,
      );

      final pending = await initiator.pending(const ListPendingPairingInput());
      expect((pending as PendingPairingsSuccess).sessions, isEmpty);
    },
  );

  test('a tampered accept signature is rejected', () async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceA = identityService(localA);
    final serviceB = identityService(localB);

    final responder = registry(identity: serviceB);
    final loopback = _LoopbackPairingTransport(
      responder: responder,
      responderIdentity: serviceB,
      responderEndpoints: <TrustedEndpoint>[endpointB],
      tamper: _Tamper.signature,
    );
    final initiator = registry(identity: serviceA, transport: loopback);

    final started = await initiator.start(
      StartPairingInput(
        endpoint: endpointB,
        localEndpoints: <TrustedEndpoint>[endpointA],
      ),
    );

    expect(started, isA<PairingSessionFailed>());
    expect(
      (started as PairingSessionFailed).error.code,
      PairingRegistry.acceptInvalidCode,
    );
  });

  test('receiveRequest rejects an invalid request signature', () async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceB = identityService(localB);
    final responder = registry(identity: serviceB);

    final payload = PairingRequestPayload(
      pairingId: crypto.guidV4(),
      transport: PairingTransport.http,
      initiatorDeviceId: localA.deviceId,
      initiatorName: localA.name,
      initiatorPublicKey: localA.publicKey,
      initiatorNonce: crypto.randomBytes(32),
      initiatorEndpoints: <TrustedEndpoint>[endpointA],
      signature: List<int>.filled(64, 0),
    );

    final received = await responder.receiveRequest(
      ReceivePairingRequestInput(
        payload: payload,
        rawBytes: PairingPayloadCodec.encodeRequest(payload),
        responderEndpoints: <TrustedEndpoint>[endpointB],
      ),
    );

    expect(received, isA<ReceivePairingRequestFailed>());
    expect(
      (received as ReceivePairingRequestFailed).error.code,
      PairingRegistry.requestInvalidCode,
    );
  });

  test('the same request cannot be replayed', () async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceA = identityService(localA);
    final serviceB = identityService(localB);
    final responder = registry(identity: serviceB);

    final request = await signedRequest(
      identity: serviceA,
      local: localA,
      pairingId: crypto.guidV4(),
    );
    final input = ReceivePairingRequestInput(
      payload: request,
      rawBytes: PairingPayloadCodec.encodeRequest(request),
      responderEndpoints: <TrustedEndpoint>[endpointB],
    );

    final first = await responder.receiveRequest(input);
    expect(first, isA<ReceivePairingRequestSuccess>());

    final replay = await responder.receiveRequest(input);
    expect(replay, isA<ReceivePairingRequestFailed>());
    expect(
      (replay as ReceivePairingRequestFailed).error.code,
      PairingRegistry.duplicateCode,
    );

    final pending = await responder.pending(const ListPendingPairingInput());
    expect((pending as PendingPairingsSuccess).sessions.length, 1);
  });

  test('rate limiting rejects the eleventh request of a minute', () async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceA = identityService(localA);
    final serviceB = identityService(localB);
    final responder = registry(identity: serviceB, maxPending: 100);

    for (var index = 0; index < 10; index++) {
      final request = await signedRequest(
        identity: serviceA,
        local: localA,
        pairingId: crypto.guidV4(),
      );
      final received = await responder.receiveRequest(
        ReceivePairingRequestInput(
          payload: request,
          rawBytes: PairingPayloadCodec.encodeRequest(request),
          responderEndpoints: <TrustedEndpoint>[endpointB],
        ),
      );
      expect(received, isA<ReceivePairingRequestSuccess>());
    }

    final extra = await signedRequest(
      identity: serviceA,
      local: localA,
      pairingId: crypto.guidV4(),
    );
    final limited = await responder.receiveRequest(
      ReceivePairingRequestInput(
        payload: extra,
        rawBytes: PairingPayloadCodec.encodeRequest(extra),
        responderEndpoints: <TrustedEndpoint>[endpointB],
      ),
    );

    expect(limited, isA<ReceivePairingRequestFailed>());
    expect(
      (limited as ReceivePairingRequestFailed).error.code,
      PairingRegistry.rateLimitedCode,
    );
  });

  test('an expired session is reported as expired', () async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceA = identityService(localA);
    final serviceB = identityService(localB);

    final responder = registry(identity: serviceB);
    final loopback = _LoopbackPairingTransport(
      responder: responder,
      responderIdentity: serviceB,
      responderEndpoints: <TrustedEndpoint>[endpointB],
    );
    final initiator = registry(identity: serviceA, transport: loopback);

    final started = await initiator.start(
      StartPairingInput(
        endpoint: endpointB,
        localEndpoints: <TrustedEndpoint>[endpointA],
      ),
    );
    final view = successView(started);

    clock = clock.add(const Duration(minutes: 11));

    final status = await initiator.status(
      PairingIdInput(pairingId: view.pairingId),
    );
    final expired = successView(status);

    expect(expired.phase, PairingPhase.expired);
    expect(expired.phase.isTerminal, isTrue);
    expect(expired.lastError, PairingRegistry.expiredCode);
  });

  test('pending lists the responder session ordered by creation', () async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceA = identityService(localA);
    final serviceB = identityService(localB);
    final responder = registry(identity: serviceB);

    final request = await signedRequest(
      identity: serviceA,
      local: localA,
      pairingId: crypto.guidV4(),
    );
    await responder.receiveRequest(
      ReceivePairingRequestInput(
        payload: request,
        rawBytes: PairingPayloadCodec.encodeRequest(request),
        responderEndpoints: <TrustedEndpoint>[endpointB],
      ),
    );

    final pending = await responder.pending(const ListPendingPairingInput());

    expect(pending, isA<PendingPairingsSuccess>());
    final sessions = (pending as PendingPairingsSuccess).sessions;
    expect(sessions.length, 1);
    expect(sessions.single.role, PairingRole.responder);
    expect(sessions.single.phase, PairingPhase.awaitingLocalConfirm);
  });
}

enum _Tamper { none, sas, signature }

final class _LoopbackPairingTransport implements IPairingTransport {
  _LoopbackPairingTransport({
    required this.responder,
    required this.responderIdentity,
    required List<TrustedEndpoint> responderEndpoints,
    this.tamper = _Tamper.none,
  }) : responderEndpoints = List<TrustedEndpoint>.unmodifiable(
         responderEndpoints,
       );

  final PairingRegistry responder;
  final ITrustedIdentityService responderIdentity;
  final List<TrustedEndpoint> responderEndpoints;
  final _Tamper tamper;

  PairingRequestPayload? lastRequest;

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) async {
    lastRequest = request;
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
      ReceivePairingRequestSuccess(accept: final accept) => await _tampered(
        accept,
      ),
    };
  }

  Future<Result<PairingAcceptPayload>> _tampered(
    PairingAcceptPayload accept,
  ) async {
    if (tamper == _Tamper.signature) {
      final corrupted = List<int>.from(accept.signature!);
      corrupted[0] = corrupted[0] ^ 0xFF;
      return Success<PairingAcceptPayload>(
        accept.copyWith(signature: corrupted),
      );
    }
    if (tamper == _Tamper.sas) {
      return _tamperedSas(accept);
    }
    return Success<PairingAcceptPayload>(accept);
  }

  Future<Result<PairingAcceptPayload>> _tamperedSas(
    PairingAcceptPayload accept,
  ) async {
    final altered = PairingAcceptPayload(
      schemaVersion: accept.schemaVersion,
      pairingId: accept.pairingId,
      transport: accept.transport,
      responderDeviceId: accept.responderDeviceId,
      responderName: accept.responderName,
      responderPublicKey: accept.responderPublicKey,
      responderNonce: accept.responderNonce,
      responderEndpoints: accept.responderEndpoints,
      requestDigest: accept.requestDigest,
      sas: accept.sas == '000000' ? '000001' : '000000',
      signature: accept.signature,
    );
    final signed = await responderIdentity.sign(
      SignIdentityInput(
        message: PairingPayloadCodec.acceptSigningBytes(altered),
      ),
    );
    return switch (signed) {
      SignIdentitySuccess(:final signature) => Success<PairingAcceptPayload>(
        altered.copyWith(signature: signature),
      ),
      SignIdentityFailed(:final error) => Failure<PairingAcceptPayload>(error),
    };
  }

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
