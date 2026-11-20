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
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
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

  PairingSessionView successView(PairingSessionOutput output) {
    expect(output, isA<PairingSessionSuccess>());
    return (output as PairingSessionSuccess).view;
  }

  String wrongSas(String sas) => sas == '000000' ? '000001' : '000000';

  /// Arranca un pareo entre A (iniciador) y B (respondedor) y devuelve el
  /// contexto con ambos registros y el loopback.
  Future<_PairingContext> startPairing({bool tamperConfirm = false}) async {
    final localA = await makeIdentity('node-a');
    final localB = await makeIdentity('node-b');
    final serviceA = identityService(localA);
    final serviceB = identityService(localB);

    final responder = registry(identity: serviceB);
    final loopback = _LoopbackPairingTransport(
      responder: responder,
      responderEndpoints: <TrustedEndpoint>[endpointB],
      tamperConfirm: tamperConfirm,
    );
    final initiator = registry(identity: serviceA, transport: loopback);

    final started = await initiator.start(
      StartPairingInput(
        endpoint: endpointB,
        localEndpoints: <TrustedEndpoint>[endpointA],
      ),
    );
    final view = successView(started);
    return _PairingContext(
      initiator: initiator,
      responder: responder,
      loopback: loopback,
      pairingId: view.pairingId,
      sas: view.sas,
    );
  }

  test('full flow confirms both sides after a refresh', () async {
    final context = await startPairing();

    final initiatorFirst = successView(
      await context.initiator.localConfirm(
        LocalConfirmPairingInput(
          pairingId: context.pairingId,
          sas: context.sas,
        ),
      ),
    );
    expect(initiatorFirst.localConfirmed, isTrue);
    expect(initiatorFirst.remoteConfirmed, isFalse);
    expect(initiatorFirst.phase, PairingPhase.awaitingRemoteConfirm);
    expect(context.loopback.confirmCalls, 1);

    final responderView = successView(
      await context.responder.localConfirm(
        LocalConfirmPairingInput(
          pairingId: context.pairingId,
          sas: context.sas,
        ),
      ),
    );
    expect(responderView.phase, PairingPhase.confirmed);
    expect(responderView.localConfirmed, isTrue);
    expect(responderView.remoteConfirmed, isTrue);

    final refreshed = successView(
      await context.initiator.refresh(
        PairingIdInput(pairingId: context.pairingId),
      ),
    );
    expect(refreshed.phase, PairingPhase.confirmed);
    expect(refreshed.localConfirmed, isTrue);
    expect(refreshed.remoteConfirmed, isTrue);
    expect(context.loopback.confirmCalls, 2);

    final responderStatus = successView(
      await context.responder.status(
        PairingIdInput(pairingId: context.pairingId),
      ),
    );
    final initiatorStatus = successView(
      await context.initiator.status(
        PairingIdInput(pairingId: context.pairingId),
      ),
    );
    expect(responderStatus.phase, PairingPhase.confirmed);
    expect(initiatorStatus.sas, responderStatus.sas);

    final localConfirm = context.loopback.lastConfirm;
    expect(localConfirm, isNotNull);
    expect(localConfirm!.signature, hasLength(64));
  });

  test(
    'responder confirming first lets the initiator finish without refresh',
    () async {
      final context = await startPairing();

      final responderFirst = successView(
        await context.responder.localConfirm(
          LocalConfirmPairingInput(
            pairingId: context.pairingId,
            sas: context.sas,
          ),
        ),
      );
      expect(responderFirst.localConfirmed, isTrue);
      expect(responderFirst.remoteConfirmed, isFalse);
      expect(responderFirst.phase, PairingPhase.awaitingRemoteConfirm);

      final initiatorView = successView(
        await context.initiator.localConfirm(
          LocalConfirmPairingInput(
            pairingId: context.pairingId,
            sas: context.sas,
          ),
        ),
      );
      expect(initiatorView.phase, PairingPhase.confirmed);
      expect(initiatorView.remoteConfirmed, isTrue);
      expect(context.loopback.confirmCalls, 1);

      final responderStatus = successView(
        await context.responder.status(
          PairingIdInput(pairingId: context.pairingId),
        ),
      );
      expect(responderStatus.phase, PairingPhase.confirmed);
      expect(responderStatus.remoteConfirmed, isTrue);

      final repeat = await context.responder.receiveConfirm(
        ReceivePairingConfirmInput(payload: context.loopback.lastConfirm!),
      );
      expect(repeat, isA<PairingConfirmSuccess>());
      final payload = (repeat as PairingConfirmSuccess).localConfirmPayload;
      expect(payload, isNotNull);
      expect(payload!.signature, hasLength(64));
    },
  );

  test('a mismatched SAS fails before signing or sending', () async {
    final context = await startPairing();

    final failed = await context.initiator.localConfirm(
      LocalConfirmPairingInput(
        pairingId: context.pairingId,
        sas: wrongSas(context.sas),
      ),
    );

    expect(failed, isA<PairingSessionFailed>());
    expect(
      (failed as PairingSessionFailed).error.code,
      PairingRegistry.sasMismatchCode,
    );
    expect(context.loopback.confirmCalls, 0);

    final status = successView(
      await context.initiator.status(
        PairingIdInput(pairingId: context.pairingId),
      ),
    );
    expect(status.phase, PairingPhase.awaitingLocalConfirm);
    expect(status.localConfirmed, isFalse);
    expect(status.remoteConfirmed, isFalse);
  });

  test('a tampered peer confirm fails the initiator session', () async {
    final context = await startPairing();

    await context.responder.localConfirm(
      LocalConfirmPairingInput(pairingId: context.pairingId, sas: context.sas),
    );
    context.loopback.tamperConfirm = true;

    final failed = await context.initiator.localConfirm(
      LocalConfirmPairingInput(pairingId: context.pairingId, sas: context.sas),
    );

    expect(failed, isA<PairingSessionFailed>());
    expect(
      (failed as PairingSessionFailed).error.code,
      PairingRegistry.confirmInvalidCode,
    );

    final status = successView(
      await context.initiator.status(
        PairingIdInput(pairingId: context.pairingId),
      ),
    );
    expect(status.phase, PairingPhase.failed);
    expect(status.lastError, PairingRegistry.confirmInvalidCode);
    expect(status.localConfirmed, isTrue);
    expect(status.remoteConfirmed, isFalse);
  });

  test(
    'a transport built to tamper the peer confirm fails the initiator',
    () async {
      final context = await startPairing(tamperConfirm: true);

      await context.responder.localConfirm(
        LocalConfirmPairingInput(
          pairingId: context.pairingId,
          sas: context.sas,
        ),
      );

      final failed = await context.initiator.localConfirm(
        LocalConfirmPairingInput(
          pairingId: context.pairingId,
          sas: context.sas,
        ),
      );

      expect(failed, isA<PairingSessionFailed>());
      expect(
        (failed as PairingSessionFailed).error.code,
        'pairing_confirm_invalid',
      );

      final status = successView(
        await context.initiator.status(
          PairingIdInput(pairingId: context.pairingId),
        ),
      );
      expect(status.phase, PairingPhase.failed);
      expect(status.lastError, PairingRegistry.confirmInvalidCode);
    },
  );

  test(
    'a rejected responder makes the initiator fail with pairing_rejected',
    () async {
      final context = await startPairing();

      final rejected = successView(
        await context.responder.reject(
          PairingIdInput(pairingId: context.pairingId),
        ),
      );
      expect(rejected.phase, PairingPhase.rejected);

      final failed = await context.initiator.localConfirm(
        LocalConfirmPairingInput(
          pairingId: context.pairingId,
          sas: context.sas,
        ),
      );
      expect(failed, isA<PairingSessionFailed>());
      expect(
        (failed as PairingSessionFailed).error.code,
        PairingRegistry.rejectedCode,
      );

      final status = successView(
        await context.initiator.status(
          PairingIdInput(pairingId: context.pairingId),
        ),
      );
      expect(status.phase, PairingPhase.rejected);
      expect(status.lastError, PairingRegistry.rejectedCode);
    },
  );

  test('cancel closes the session without sending anything', () async {
    final context = await startPairing();

    final cancelled = successView(
      await context.initiator.cancel(
        PairingIdInput(pairingId: context.pairingId),
      ),
    );
    expect(cancelled.phase, PairingPhase.cancelled);
    expect(cancelled.lastError, PairingRegistry.cancelledCode);
    expect(context.loopback.confirmCalls, 0);

    final again = successView(
      await context.initiator.cancel(
        PairingIdInput(pairingId: context.pairingId),
      ),
    );
    expect(again.phase, PairingPhase.cancelled);
  });

  test('local and remote confirms are idempotent after confirmation', () async {
    final context = await startPairing();

    await context.initiator.localConfirm(
      LocalConfirmPairingInput(pairingId: context.pairingId, sas: context.sas),
    );
    await context.responder.localConfirm(
      LocalConfirmPairingInput(pairingId: context.pairingId, sas: context.sas),
    );
    await context.initiator.refresh(
      PairingIdInput(pairingId: context.pairingId),
    );

    final initiatorAgain = successView(
      await context.initiator.localConfirm(
        LocalConfirmPairingInput(pairingId: context.pairingId),
      ),
    );
    expect(initiatorAgain.phase, PairingPhase.confirmed);

    final responderAgain = successView(
      await context.responder.localConfirm(
        LocalConfirmPairingInput(pairingId: context.pairingId),
      ),
    );
    expect(responderAgain.phase, PairingPhase.confirmed);

    final confirmAgain = await context.responder.receiveConfirm(
      ReceivePairingConfirmInput(payload: context.loopback.lastConfirm!),
    );
    expect(confirmAgain, isA<PairingConfirmSuccess>());
    expect(
      (confirmAgain as PairingConfirmSuccess).localConfirmPayload,
      isNotNull,
    );
  });

  test(
    'refresh without a local confirmation returns the current view',
    () async {
      final context = await startPairing();

      final refreshed = successView(
        await context.initiator.refresh(
          PairingIdInput(pairingId: context.pairingId),
        ),
      );

      expect(refreshed.phase, PairingPhase.awaitingLocalConfirm);
      expect(refreshed.localConfirmed, isFalse);
      expect(context.loopback.confirmCalls, 0);
    },
  );
}

final class _PairingContext {
  _PairingContext({
    required this.initiator,
    required this.responder,
    required this.loopback,
    required this.pairingId,
    required this.sas,
  });

  final PairingRegistry initiator;
  final PairingRegistry responder;
  final _LoopbackPairingTransport loopback;
  final String pairingId;
  final String sas;
}

/// Transporte que no debería usarse en los tests de confirmación.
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

final class _LoopbackPairingTransport implements IPairingTransport {
  _LoopbackPairingTransport({
    required this.responder,
    required List<TrustedEndpoint> responderEndpoints,
    this.tamperConfirm = false,
  }) : responderEndpoints = List<TrustedEndpoint>.unmodifiable(
         responderEndpoints,
       );

  final PairingRegistry responder;
  final List<TrustedEndpoint> responderEndpoints;
  bool tamperConfirm;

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
      ReceivePairingRequestSuccess(accept: final accept) =>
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

    switch (output) {
      case PairingConfirmFailed(:final error):
        return Failure<PairingConfirmPayload?>(error);
      case PairingConfirmSuccess(:final localConfirmPayload):
        final payload = localConfirmPayload;
        if (payload == null) {
          return const Success<PairingConfirmPayload?>(null);
        }
        if (!tamperConfirm) {
          return Success<PairingConfirmPayload?>(payload);
        }
        final corrupted = List<int>.from(payload.signature);
        corrupted[0] = corrupted[0] ^ 0xFF;
        return Success<PairingConfirmPayload?>(
          payload.copyWith(signature: corrupted),
        );
    }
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
