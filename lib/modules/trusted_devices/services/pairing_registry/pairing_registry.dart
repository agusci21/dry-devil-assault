// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_sas.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_signing_bytes.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/i_pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/i_nonce_store.dart';

/// State machine en memoria del pareo mutuo.
///
/// Implementa el inicio ([start]), la recepción ([receiveRequest]) y la
/// confirmación mutua ([localConfirm], [receiveConfirm], [refresh]) con
/// verificación de firmas, consumo de nonces y SAS derivado. [reject] y
/// [cancel] cierran la sesión localmente; el peer se entera al reenviar su
/// confirmación o al expirar.
///
/// Guarda las sesiones en un [Map] privado; no persiste ni hace I/O propia.
final class PairingRegistry implements IPairingRegistry {
  PairingRegistry({
    required ITrustedIdentityService identity,
    required ICryptoEngine crypto,
    required INonceStore nonces,
    required IPairingTransport transport,
    DateTime Function()? now,
    Duration sessionTtl = const Duration(minutes: 10),
    int maxPending = 5,
    int maxAttemptsPerMinute = 10,
    int maxGlobalAttemptsPerMinute = 30,
  }) : _identity = identity,
       _crypto = crypto,
       _nonces = nonces,
       _transport = transport,
       _now = now ?? DateTime.now,
       _sessionTtl = sessionTtl,
       _maxPending = maxPending,
       _maxAttemptsPerMinute = maxAttemptsPerMinute,
       _maxGlobalAttemptsPerMinute = maxGlobalAttemptsPerMinute;

  /// Código estable cuando se supera el presupuesto de intentos.
  static const String rateLimitedCode = 'pairing_rate_limited';

  /// Código estable cuando ya existe una sesión con el mismo `pairingId`.
  static const String duplicateCode = 'pairing_duplicate';

  /// Código estable cuando un request entrante no verifica.
  static const String requestInvalidCode = 'pairing_request_invalid';

  /// Código estable cuando una aceptación no verifica.
  static const String acceptInvalidCode = 'pairing_accept_invalid';

  /// Código estable cuando un nonce ya fue consumido.
  static const String nonceReusedCode = 'pairing_nonce_reused';

  /// Código estable cuando hay demasiadas sesiones no terminales.
  static const String tooManyPendingCode = 'pairing_too_many_pending';

  /// Código estable cuando la sesión no existe.
  static const String notFoundCode = 'pairing_not_found';

  /// Código estable cuando la sesión venció.
  static const String expiredCode = 'pairing_expired';

  /// Código estable cuando el SAS mostrado no coincide con el de la sesión.
  static const String sasMismatchCode = 'pairing_sas_mismatch';

  /// Código estable cuando la confirmación del peer no verifica.
  static const String confirmInvalidCode = 'pairing_confirm_invalid';

  /// Código estable cuando no hay endpoint para enviar la confirmación.
  static const String endpointMissingCode = 'pairing_endpoint_missing';

  /// Código estable cuando el peer rechazó la sesión.
  static const String rejectedCode = 'pairing_rejected';

  /// Código estable cuando la sesión fue cancelada.
  static const String cancelledCode = 'pairing_cancelled';

  /// Código estable cuando la sesión falló.
  static const String failedCode = 'pairing_failed';

  /// Código estable cuando ya se confirmó y no admite rechazo/cancelación.
  static const String alreadyConfirmedCode = 'pairing_already_confirmed';

  static const int _keyLength = 32;
  static const int _nonceLength = 32;

  static final RegExp _sasPattern = RegExp(r'^\d{6}$');

  final ITrustedIdentityService _identity;
  final ICryptoEngine _crypto;
  final INonceStore _nonces;
  final IPairingTransport _transport;
  final DateTime Function() _now;
  final Duration _sessionTtl;
  final int _maxPending;
  final int _maxAttemptsPerMinute;
  final int _maxGlobalAttemptsPerMinute;

  final Map<String, PairingSession> _sessions = <String, PairingSession>{};
  final Map<String, List<DateTime>> _attemptsByPeer =
      <String, List<DateTime>>{};
  final List<DateTime> _globalAttempts = <DateTime>[];

  @override
  Future<PairingSessionOutput> start(StartPairingInput input) async {
    final identity = await _loadIdentity();
    switch (identity) {
      case Failure<PublicIdentity>(:final error):
        return PairingSessionFailed(error);
      case Success<PublicIdentity>(:final value):
        return _startWith(input, value);
    }
  }

  Future<PairingSessionOutput> _startWith(
    StartPairingInput input,
    PublicIdentity local,
  ) async {
    final limited = _registerAttempt(_endpointKey(input.endpoint));
    if (limited != null) return PairingSessionFailed(limited);
    if (_pendingCount() >= _maxPending) return _tooManyPending();

    final pairingId = _crypto.guidV4();
    final localNonce = _crypto.randomBytes(_nonceLength);
    final unsigned = PairingRequestPayload(
      pairingId: pairingId,
      transport: input.endpoint.transport,
      initiatorDeviceId: local.deviceId,
      initiatorName: local.name,
      initiatorPublicKey: local.publicKey,
      initiatorNonce: localNonce,
      initiatorEndpoints: input.localEndpoints,
    );

    final signature = await _sign(
      PairingPayloadCodec.requestSigningBytes(unsigned),
    );
    switch (signature) {
      case Failure<List<int>>(:final error):
        return PairingSessionFailed(error);
      case Success<List<int>>(:final value):
        final signed = unsigned.copyWith(signature: value);
        final wireBytes = PairingPayloadCodec.encodeRequest(signed);
        final digest = _crypto.sha256Hex(wireBytes);

        final sent = await _transport.sendRequest(
          request: signed,
          endpoint: input.endpoint,
        );
        switch (sent) {
          case Failure<PairingAcceptPayload>(:final error):
            return PairingSessionFailed(error);
          case Success<PairingAcceptPayload>(value: final accept):
            final validated = await _validateAccept(
              accept: accept,
              local: local,
              localNonce: localNonce,
              pairingId: pairingId,
              transport: input.endpoint.transport,
              requestDigest: digest,
            );
            switch (validated) {
              case Failure<PairingTranscript>(:final error):
                return PairingSessionFailed(error);
              case Success<PairingTranscript>(value: final transcript):
                return _storeStartedSession(
                  input: input,
                  local: local,
                  pairingId: pairingId,
                  localNonce: localNonce,
                  accept: accept,
                  transcript: transcript,
                );
            }
        }
    }
  }

  PairingSessionOutput _storeStartedSession({
    required StartPairingInput input,
    required PublicIdentity local,
    required String pairingId,
    required List<int> localNonce,
    required PairingAcceptPayload accept,
    required PairingTranscript transcript,
  }) {
    final now = _now();
    // Unión deduplicada: un pareo iniciado por BT conserva la MAC aunque el
    // accept del peer solo traiga sus endpoints HTTP.
    final peerEndpoints = _mergeEndpoints(
      accept.responderEndpoints,
      input.endpoint,
    );
    final session = PairingSession(
      pairingId: pairingId,
      role: PairingRole.initiator,
      phase: PairingPhase.awaitingLocalConfirm,
      transport: input.endpoint.transport,
      localDeviceId: local.deviceId,
      localName: local.name,
      localPublicKey: local.publicKey,
      localNonce: localNonce,
      localEndpoints: input.localEndpoints,
      localFingerprint: _crypto.sha256Hex(local.publicKey),
      peerDeviceId: accept.responderDeviceId,
      peerName: accept.responderName,
      peerPublicKey: accept.responderPublicKey,
      peerFingerprint: _crypto.sha256Hex(accept.responderPublicKey),
      peerNonce: accept.responderNonce,
      peerEndpoints: peerEndpoints,
      sas: accept.sas,
      transcript: transcript,
      requestEndpoint: input.endpoint,
      localConfirmed: false,
      remoteConfirmed: false,
      localConfirmSignature: null,
      remoteConfirmSignature: null,
      createdAt: now,
      expiresAt: now.add(_sessionTtl),
      lastError: null,
      // Un pareo iniciado desde acá apunta a otro Dry Devil completo.
      peerRole: TrustedDeviceRole.peer,
    );
    _sessions[pairingId] = session;
    return PairingSessionSuccess(view: session.toView());
  }

  Future<Result<PairingTranscript>> _validateAccept({
    required PairingAcceptPayload accept,
    required PublicIdentity local,
    required List<int> localNonce,
    required String pairingId,
    required PairingTransport transport,
    required String requestDigest,
  }) async {
    if (accept.pairingId != pairingId) return _invalidAccept();
    if (accept.transport != transport) return _invalidAccept();
    if (accept.responderDeviceId.isEmpty ||
        accept.responderDeviceId == local.deviceId) {
      return _invalidAccept();
    }
    if (accept.requestDigest != requestDigest) return _invalidAccept();
    if (accept.responderPublicKey.length != _keyLength ||
        accept.responderNonce.length != _nonceLength) {
      return _invalidAccept();
    }
    if (!_sasPattern.hasMatch(accept.sas)) return _invalidAccept();

    final signature = accept.signature;
    if (signature == null) return _invalidAccept();

    final verified = await _verify(
      publicKey: accept.responderPublicKey,
      message: PairingPayloadCodec.acceptSigningBytes(accept),
      signature: signature,
    );
    switch (verified) {
      case Failure<bool>(:final error):
        return Failure<PairingTranscript>(error);
      case Success<bool>(:final value):
        if (!value) return _invalidAccept();
    }

    final nonceIsNew = _nonces.consume(
      scope: 'pairing-accept:${accept.responderDeviceId}',
      nonce: base64Encode(accept.responderNonce),
      ttl: _sessionTtl,
    );
    if (!nonceIsNew) return _invalidAccept();

    final transcript = PairingTranscript(
      pairingId: pairingId,
      transport: transport,
      initiatorDeviceId: local.deviceId,
      initiatorPublicKey: local.publicKey,
      initiatorNonce: localNonce,
      responderDeviceId: accept.responderDeviceId,
      responderPublicKey: accept.responderPublicKey,
      responderNonce: accept.responderNonce,
      sas: accept.sas,
    );
    final sas = PairingSas.derive(crypto: _crypto, transcript: transcript);
    if (sas != accept.sas) return _invalidAccept();

    return Success(transcript);
  }

  @override
  Future<ReceivePairingRequestOutput> receiveRequest(
    ReceivePairingRequestInput input,
  ) async {
    final identity = await _loadIdentity();
    switch (identity) {
      case Failure<PublicIdentity>(:final error):
        return ReceivePairingRequestFailed(error);
      case Success<PublicIdentity>(:final value):
        return _receiveWith(input, value);
    }
  }

  Future<ReceivePairingRequestOutput> _receiveWith(
    ReceivePairingRequestInput input,
    PublicIdentity local,
  ) async {
    final payload = input.payload;
    final limited = _registerAttempt(payload.initiatorDeviceId);
    if (limited != null) return ReceivePairingRequestFailed(limited);
    if (_pendingCount() >= _maxPending) {
      return const ReceivePairingRequestFailed(
        InvalidOperation(tooManyPendingCode),
      );
    }
    if (_sessions.containsKey(payload.pairingId)) {
      return const ReceivePairingRequestFailed(InvalidOperation(duplicateCode));
    }
    if (payload.initiatorDeviceId.isEmpty ||
        payload.initiatorPublicKey.length != _keyLength ||
        payload.initiatorNonce.length != _nonceLength) {
      return _invalidRequest();
    }

    final signature = payload.signature;
    if (signature == null) return _invalidRequest();

    final verified = await _verify(
      publicKey: payload.initiatorPublicKey,
      message: PairingPayloadCodec.requestSigningBytes(payload),
      signature: signature,
    );
    switch (verified) {
      case Failure<bool>(:final error):
        return ReceivePairingRequestFailed(error);
      case Success<bool>(:final value):
        if (!value) return _invalidRequest();
    }

    final nonceIsNew = _nonces.consume(
      scope: 'pairing:${payload.initiatorDeviceId}',
      nonce: base64Encode(payload.initiatorNonce),
      ttl: _sessionTtl,
    );
    if (!nonceIsNew) {
      return const ReceivePairingRequestFailed(
        InvalidOperation(nonceReusedCode),
      );
    }

    final responderNonce = _crypto.randomBytes(_nonceLength);
    final sas = _deriveSas(
      payload: payload,
      local: local,
      responderNonce: responderNonce,
    );
    final unsigned = PairingAcceptPayload(
      pairingId: payload.pairingId,
      transport: payload.transport,
      responderDeviceId: local.deviceId,
      responderName: local.name,
      responderPublicKey: local.publicKey,
      responderNonce: responderNonce,
      responderEndpoints: input.responderEndpoints,
      requestDigest: _crypto.sha256Hex(input.rawBytes),
      sas: sas,
    );

    final signatureResult = await _sign(
      PairingPayloadCodec.acceptSigningBytes(unsigned),
    );
    switch (signatureResult) {
      case Failure<List<int>>(:final error):
        return ReceivePairingRequestFailed(error);
      case Success<List<int>>(:final value):
        final accept = unsigned.copyWith(signature: value);
        return _storeReceivedSession(
          input: input,
          local: local,
          responderNonce: responderNonce,
          accept: accept,
        );
    }
  }

  String _deriveSas({
    required PairingRequestPayload payload,
    required PublicIdentity local,
    required List<int> responderNonce,
  }) {
    // `sas` no participa de la derivación: se usa un valor vacío para el
    // transcript previo y luego la sesión guarda el transcript con el SAS real.
    final transcript = PairingTranscript(
      pairingId: payload.pairingId,
      transport: payload.transport,
      initiatorDeviceId: payload.initiatorDeviceId,
      initiatorPublicKey: payload.initiatorPublicKey,
      initiatorNonce: payload.initiatorNonce,
      responderDeviceId: local.deviceId,
      responderPublicKey: local.publicKey,
      responderNonce: responderNonce,
      sas: '',
    );
    return PairingSas.derive(crypto: _crypto, transcript: transcript);
  }

  ReceivePairingRequestOutput _storeReceivedSession({
    required ReceivePairingRequestInput input,
    required PublicIdentity local,
    required List<int> responderNonce,
    required PairingAcceptPayload accept,
  }) {
    final payload = input.payload;
    final now = _now();
    final transcript = PairingTranscript(
      pairingId: payload.pairingId,
      transport: payload.transport,
      initiatorDeviceId: payload.initiatorDeviceId,
      initiatorPublicKey: payload.initiatorPublicKey,
      initiatorNonce: payload.initiatorNonce,
      responderDeviceId: local.deviceId,
      responderPublicKey: local.publicKey,
      responderNonce: responderNonce,
      sas: accept.sas,
    );
    final session = PairingSession(
      pairingId: payload.pairingId,
      role: PairingRole.responder,
      phase: PairingPhase.awaitingLocalConfirm,
      transport: payload.transport,
      localDeviceId: local.deviceId,
      localName: local.name,
      localPublicKey: local.publicKey,
      localNonce: responderNonce,
      localEndpoints: input.responderEndpoints,
      localFingerprint: _crypto.sha256Hex(local.publicKey),
      peerDeviceId: payload.initiatorDeviceId,
      peerName: payload.initiatorName,
      peerPublicKey: payload.initiatorPublicKey,
      peerFingerprint: _crypto.sha256Hex(payload.initiatorPublicKey),
      peerNonce: payload.initiatorNonce,
      peerEndpoints: payload.initiatorEndpoints,
      sas: accept.sas,
      transcript: transcript,
      requestEndpoint: null,
      localConfirmed: false,
      remoteConfirmed: false,
      localConfirmSignature: null,
      remoteConfirmSignature: null,
      createdAt: now,
      expiresAt: now.add(_sessionTtl),
      lastError: null,
      // El rol declarado por el iniciador manda; un request viejo sin el
      // campo se trata como Dry Devil peer.
      peerRole: payload.initiatorRole ?? TrustedDeviceRole.peer,
    );
    _sessions[session.pairingId] = session;
    return ReceivePairingRequestSuccess(accept: accept, view: session.toView());
  }

  @override
  Future<PairingSessionOutput> status(PairingIdInput input) async {
    final session = _sessions[input.pairingId];
    if (session == null) {
      return const PairingSessionFailed(NotFound(notFoundCode));
    }
    return PairingSessionSuccess(view: _expireIfNeeded(session).toView());
  }

  @override
  Future<PendingPairingsOutput> pending(ListPendingPairingInput input) async {
    final now = _now();
    final sessions = <PairingSession>[];
    for (final session in _sessions.values.toList(growable: false)) {
      final current = _expireIfNeeded(session, now: now);
      if (!current.phase.isTerminal) sessions.add(current);
    }
    sessions.sort((a, b) {
      final byCreated = a.createdAt.compareTo(b.createdAt);
      return byCreated != 0 ? byCreated : a.pairingId.compareTo(b.pairingId);
    });
    return PendingPairingsSuccess(
      sessions: sessions.map((session) => session.toView()).toList(),
    );
  }

  @override
  Future<PairingSessionOutput> localConfirm(
    LocalConfirmPairingInput input,
  ) async {
    final session = _sessions[input.pairingId];
    if (session == null) {
      return const PairingSessionFailed(NotFound(notFoundCode));
    }

    final current = _expireIfNeeded(session);
    if (current.phase == PairingPhase.confirmed) {
      return PairingSessionSuccess(view: current.toView());
    }
    if (current.phase.isTerminal) {
      return PairingSessionFailed(
        InvalidOperation(_terminalErrorCode(current.phase)),
      );
    }
    if (input.sas != null && input.sas != current.sas) {
      return const PairingSessionFailed(InvalidOperation(sasMismatchCode));
    }

    var working = current;
    if (working.localConfirmSignature == null) {
      if (working.role == PairingRole.initiator &&
          _confirmEndpoint(working) == null) {
        return const PairingSessionFailed(
          InvalidOperation(endpointMissingCode),
        );
      }
      final signature = await _sign(
        PairingSigningBytes.forDomain(
          PairingDomain.confirm,
          working.transcript,
        ),
      );
      switch (signature) {
        case Failure<List<int>>(:final error):
          return PairingSessionFailed(error);
        case Success<List<int>>(:final value):
          working = working.copyWith(
            localConfirmed: true,
            localConfirmSignature: value,
          );
      }
    } else if (!working.localConfirmed) {
      working = working.copyWith(localConfirmed: true);
    }

    final confirm = PairingConfirmPayload(
      pairingId: working.pairingId,
      role: working.role,
      signature: working.localConfirmSignature!,
    );

    if (working.role == PairingRole.responder) {
      final phase = working.remoteConfirmed
          ? PairingPhase.confirmed
          : PairingPhase.awaitingRemoteConfirm;
      final updated = _store(working.copyWith(phase: phase, lastError: null));
      return PairingSessionSuccess(view: updated.toView());
    }

    final endpoint = _confirmEndpoint(working);
    if (endpoint == null) {
      return const PairingSessionFailed(InvalidOperation(endpointMissingCode));
    }
    return _sendConfirmToPeer(working, confirm, endpoint);
  }

  @override
  Future<PairingConfirmOutput> receiveConfirm(
    ReceivePairingConfirmInput input,
  ) async {
    final payload = input.payload;
    final session = _sessions[payload.pairingId];
    if (session == null) {
      return const PairingConfirmFailed(NotFound(notFoundCode));
    }

    final current = _expireIfNeeded(session);
    if (current.phase == PairingPhase.confirmed) {
      return PairingConfirmSuccess(
        view: current.toView(),
        localConfirmPayload: _localConfirmPayload(current),
      );
    }
    if (current.phase.isTerminal) {
      return PairingConfirmFailed(
        InvalidOperation(_terminalErrorCode(current.phase)),
      );
    }
    if (payload.role != current.role.opposite) {
      return const PairingConfirmFailed(InvalidOperation(confirmInvalidCode));
    }

    final verified = await _verifyPeerConfirm(current, payload);
    switch (verified) {
      case Failure<bool>(:final error):
        return PairingConfirmFailed(error);
      case Success<bool>(:final value):
        if (!value) {
          return const PairingConfirmFailed(
            InvalidOperation(confirmInvalidCode),
          );
        }
    }

    if (current.remoteConfirmed) {
      return PairingConfirmSuccess(
        view: current.toView(),
        localConfirmPayload: _localConfirmPayload(current),
      );
    }

    final phase = current.localConfirmed
        ? PairingPhase.confirmed
        : PairingPhase.awaitingLocalConfirm;
    final updated = _store(
      current.copyWith(
        remoteConfirmed: true,
        remoteConfirmSignature: payload.signature,
        phase: phase,
        lastError: null,
      ),
    );
    return PairingConfirmSuccess(
      view: updated.toView(),
      localConfirmPayload: _localConfirmPayload(updated),
    );
  }

  @override
  Future<PairingSessionOutput> refresh(PairingIdInput input) async {
    final session = _sessions[input.pairingId];
    if (session == null) {
      return const PairingSessionFailed(NotFound(notFoundCode));
    }

    final current = _expireIfNeeded(session);
    if (current.phase.isTerminal) {
      return PairingSessionSuccess(view: current.toView());
    }

    final signature = current.localConfirmSignature;
    if (current.role != PairingRole.initiator ||
        !current.localConfirmed ||
        current.remoteConfirmed ||
        signature == null) {
      return PairingSessionSuccess(view: current.toView());
    }

    final endpoint = _confirmEndpoint(current);
    if (endpoint == null) {
      _store(current.copyWith(lastError: endpointMissingCode));
      return PairingSessionFailed(const InvalidOperation(endpointMissingCode));
    }

    final confirm = PairingConfirmPayload(
      pairingId: current.pairingId,
      role: current.role,
      signature: signature,
    );
    return _sendConfirmToPeer(current, confirm, endpoint);
  }

  @override
  Future<PairingSessionOutput> reject(PairingIdInput input) =>
      _terminate(input, PairingPhase.rejected, rejectedCode);

  @override
  Future<PairingSessionOutput> cancel(PairingIdInput input) =>
      _terminate(input, PairingPhase.cancelled, cancelledCode);

  /// Envía [confirm] y aplica la respuesta del peer sobre [session].
  ///
  /// El peer puede devolver `null` (aún no confirmó), su confirmación firmada
  /// o un fallo. En todos los casos se persiste la fase resultante salvo que
  /// el transporte falle sin cambiar el estado del pareo.
  Future<PairingSessionOutput> _sendConfirmToPeer(
    PairingSession session,
    PairingConfirmPayload confirm,
    TrustedEndpoint endpoint,
  ) async {
    final sent = await _transport.sendConfirm(
      confirm: confirm,
      endpoint: endpoint,
    );

    switch (sent) {
      case Failure<PairingConfirmPayload?>(:final error):
        final terminalPhase = _phaseForError(error.code);
        if (terminalPhase != null) {
          _store(session.copyWith(phase: terminalPhase, lastError: error.code));
          return PairingSessionFailed(error);
        }
        _store(
          session.copyWith(
            phase: PairingPhase.awaitingRemoteConfirm,
            lastError: error.code,
          ),
        );
        return PairingSessionFailed(error);

      case Success<PairingConfirmPayload?>(value: final peerConfirm):
        if (peerConfirm == null) {
          final updated = _store(
            session.copyWith(
              phase: PairingPhase.awaitingRemoteConfirm,
              lastError: null,
            ),
          );
          return PairingSessionSuccess(view: updated.toView());
        }

        final verified = await _verifyPeerConfirm(session, peerConfirm);
        switch (verified) {
          case Failure<bool>(:final error):
            _store(
              session.copyWith(
                phase: PairingPhase.failed,
                lastError: error.code,
              ),
            );
            return PairingSessionFailed(error);
          case Success<bool>(:final value):
            if (!value) {
              _store(
                session.copyWith(
                  phase: PairingPhase.failed,
                  lastError: confirmInvalidCode,
                ),
              );
              return const PairingSessionFailed(
                InvalidOperation(confirmInvalidCode),
              );
            }
        }

        final updated = _store(
          session.copyWith(
            remoteConfirmed: true,
            remoteConfirmSignature: peerConfirm.signature,
            phase: PairingPhase.confirmed,
            lastError: null,
          ),
        );
        return PairingSessionSuccess(view: updated.toView());
    }
  }

  Future<Result<bool>> _verifyPeerConfirm(
    PairingSession session,
    PairingConfirmPayload payload,
  ) {
    if (payload.pairingId != session.pairingId) {
      return Future<Result<bool>>.value(const Success<bool>(false));
    }
    if (payload.role != session.role.opposite) {
      return Future<Result<bool>>.value(const Success<bool>(false));
    }
    return _verify(
      publicKey: session.peerPublicKey,
      message: PairingSigningBytes.forDomain(
        PairingDomain.confirm,
        session.transcript,
      ),
      signature: payload.signature,
    );
  }

  /// Confirmación propia lista para devolver al peer, si ya existe.
  PairingConfirmPayload? _localConfirmPayload(PairingSession session) {
    final signature = session.localConfirmSignature;
    if (!session.localConfirmed || signature == null) return null;
    return PairingConfirmPayload(
      pairingId: session.pairingId,
      role: session.role,
      signature: signature,
    );
  }

  /// Endpoint para enviar el confirm: el del request o el primero del peer
  /// que comparta el transporte del pareo.
  TrustedEndpoint? _confirmEndpoint(PairingSession session) {
    final requestEndpoint = session.requestEndpoint;
    if (requestEndpoint != null &&
        requestEndpoint.transport == session.transport) {
      return requestEndpoint;
    }
    for (final endpoint in session.peerEndpoints) {
      if (endpoint.transport == session.transport) return endpoint;
    }
    return null;
  }

  Future<PairingSessionOutput> _terminate(
    PairingIdInput input,
    PairingPhase target,
    String code,
  ) async {
    final session = _sessions[input.pairingId];
    if (session == null) {
      return const PairingSessionFailed(NotFound(notFoundCode));
    }

    final current = _expireIfNeeded(session);
    if (current.phase.isTerminal) {
      if (current.phase == PairingPhase.confirmed) {
        return const PairingSessionFailed(
          InvalidOperation(alreadyConfirmedCode),
        );
      }
      // Rechazar/cancelar una sesión ya cerrada (incluida la misma acción
      // repetida) devuelve la vista sin cambiar nada.
      return PairingSessionSuccess(view: current.toView());
    }

    final updated = _store(current.copyWith(phase: target, lastError: code));
    return PairingSessionSuccess(view: updated.toView());
  }

  /// Mapea un código de error del transporte a la fase terminal que implica,
  /// o `null` si el pareo puede reintentarse.
  PairingPhase? _phaseForError(String code) => switch (code) {
    rejectedCode => PairingPhase.rejected,
    cancelledCode => PairingPhase.cancelled,
    expiredCode => PairingPhase.expired,
    failedCode => PairingPhase.failed,
    _ => null,
  };

  String _terminalErrorCode(PairingPhase phase) => switch (phase) {
    PairingPhase.rejected => rejectedCode,
    PairingPhase.cancelled => cancelledCode,
    PairingPhase.expired => expiredCode,
    PairingPhase.confirmed => alreadyConfirmedCode,
    _ => failedCode,
  };

  PairingSession _store(PairingSession session) {
    _sessions[session.pairingId] = session;
    return session;
  }

  Future<Result<PublicIdentity>> _loadIdentity() async {
    final output = await _identity.ensureIdentity(const EnsureIdentityInput());
    return switch (output) {
      EnsureIdentitySuccess(:final identity) => Success(identity),
      EnsureIdentityFailed(:final error) => Failure(error),
    };
  }

  Future<Result<List<int>>> _sign(List<int> message) async {
    final output = await _identity.sign(SignIdentityInput(message: message));
    return switch (output) {
      SignIdentitySuccess(:final signature) => Success(signature),
      SignIdentityFailed(:final error) => Failure(error),
    };
  }

  Future<Result<bool>> _verify({
    required List<int> publicKey,
    required List<int> message,
    required List<int> signature,
  }) async {
    final output = await _identity.verify(
      VerifyIdentityInput(
        publicKey: publicKey,
        message: message,
        signature: signature,
      ),
    );
    return switch (output) {
      VerifyIdentitySuccess(:final valid) => Success(valid),
      VerifyIdentityFailed(:final error) => Failure(error),
    };
  }

  /// Expira [session] si venció; actualiza el mapa y devuelve la versión
  /// vigente.
  PairingSession _expireIfNeeded(PairingSession session, {DateTime? now}) {
    if (session.phase.isTerminal) return session;
    final at = now ?? _now();
    if (!at.isAfter(session.expiresAt)) return session;
    final expired = session.copyWith(
      phase: PairingPhase.expired,
      lastError: expiredCode,
    );
    _sessions[session.pairingId] = expired;
    return expired;
  }

  int _pendingCount() =>
      _sessions.values.where((session) => !session.phase.isTerminal).length;

  String _endpointKey(TrustedEndpoint endpoint) =>
      '${endpoint.transport.wireName}:${endpoint.host}:${endpoint.port ?? '-'}';

  /// Une [responder] con [request] descartando duplicados, en ese orden.
  static List<TrustedEndpoint> _mergeEndpoints(
    List<TrustedEndpoint> responder,
    TrustedEndpoint request,
  ) {
    final seen = <String>{};
    final merged = <TrustedEndpoint>[];
    for (final endpoint in <TrustedEndpoint>[...responder, request]) {
      final key =
          '${endpoint.transport.wireName}:${endpoint.host}:${endpoint.port ?? '-'}';
      if (seen.add(key)) merged.add(endpoint);
    }
    return merged;
  }

  /// Registra un intento y devuelve el error de rate limit si se superó.
  ///
  /// La ventana es de un minuto: los intentos viejos se purgan antes de
  /// contar. Un intento rechazado no se registra.
  AppError? _registerAttempt(String key) {
    final at = _now();
    _purgeAttempts(at.subtract(const Duration(minutes: 1)));
    final attempts = _attemptsByPeer[key] ?? <DateTime>[];
    if (attempts.length >= _maxAttemptsPerMinute ||
        _globalAttempts.length >= _maxGlobalAttemptsPerMinute) {
      return const InvalidOperation(rateLimitedCode);
    }
    attempts.add(at);
    _attemptsByPeer[key] = attempts;
    _globalAttempts.add(at);
    return null;
  }

  void _purgeAttempts(DateTime windowStart) {
    _attemptsByPeer.removeWhere((_, attempts) {
      attempts.removeWhere((at) => !at.isAfter(windowStart));
      return attempts.isEmpty;
    });
    _globalAttempts.removeWhere((at) => !at.isAfter(windowStart));
  }

  ReceivePairingRequestFailed _invalidRequest() =>
      const ReceivePairingRequestFailed(InvalidOperation(requestInvalidCode));

  PairingSessionFailed _tooManyPending() =>
      const PairingSessionFailed(InvalidOperation(tooManyPendingCode));

  Failure<PairingTranscript> _invalidAccept() =>
      const Failure<PairingTranscript>(InvalidOperation(acceptInvalidCode));
}
