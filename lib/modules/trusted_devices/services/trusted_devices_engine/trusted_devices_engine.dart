// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_operation_results.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/query/trusted_device_queries.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/i_pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_event_bus/trust_event_bus.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/i_nonce_store.dart';

/// Fachada de dominio compartida por HTTP, UI y CLI de dispositivos de
/// confianza.
///
/// Orquesta el [IPairingRegistry] y persiste el par en cuanto una sesión llega
/// a [PairingPhase.confirmed], una sola vez por `pairingId`. Expone identidad,
/// libreta, sesiones pendientes y eventos con el mismo contrato para todas las
/// superficies: no importa Flutter, no abre I/O propio y no decide transporte.
///
/// Los sobres firmados de `ping`/`pong`/`unpair` se firman y verifican acá con
/// [ITrustedIdentityService], se protegen de replay con [INonceStore] y viajan
/// por [ITrustPeerClient]: la selección del endpoint y las reglas de dominio no
/// dependen de Flutter ni del transporte concreto.
final class TrustedDevicesEngine {
  TrustedDevicesEngine({
    required IPairingRegistry registry,
    required ITrustedDevicesRepository repository,
    required ITrustedIdentityService identity,
    required ICryptoEngine crypto,
    required INonceStore nonces,
    required ITrustPeerClient peerClient,
    required TrustEventBus events,
    DateTime Function()? now,
    IAppLogger logger = const NoopAppLogger(),
  }) : _registry = registry,
       _repository = repository,
       _identity = identity,
       _events = events,
       _now = now ?? DateTime.now,
       _logger = logger,
       _crypto = crypto,
       _nonces = nonces,
       _peerClient = peerClient;

  /// Etiqueta usada cuando el par no informó un nombre visible.
  static const String defaultLabel = 'Dispositivo de confianza';

  static const String pairedMessage = 'Dispositivo vinculado';
  static const String pingMessage = 'Ping!';
  static const String pongMessage = 'Pong!';
  static const String pongSentMessage = 'Pong enviado';
  static const String pingFailedMessage = 'No se pudo enviar el ping';
  static const String pongInvalidMessage = 'El pong del par no es válido';
  static const String unpairedMessage = 'Dispositivo desvinculado';
  static const String peerUnpairedMessage = 'El par te desvinculó';

  /// Tope de endpoints que se prueban por operación.
  static const int _maxCandidates = 4;

  /// Techo cuando hay más de [_maxCandidates] endpoints con `lastOkAt`.
  static const int _maxCandidatesCeiling = 6;

  /// Segunda pasada acotada para no dejar afuera un endpoint de confianza.
  static const int _maxTrustPortFallbacks = 3;

  final IPairingRegistry _registry;
  final ITrustedDevicesRepository _repository;
  final ITrustedIdentityService _identity;
  final TrustEventBus _events;
  final DateTime Function() _now;
  final IAppLogger _logger;

  final ICryptoEngine _crypto;
  final INonceStore _nonces;
  final ITrustPeerClient _peerClient;

  /// `pairingId` ya persistidos; evita duplicar el evento `paired`.
  final Set<String> _completedPairings = <String>{};

  /// Identidad pública local (sin clave privada).
  Future<Result<PublicIdentity>> getIdentity() async {
    final output = await _identity.ensureIdentity(const EnsureIdentityInput());
    return switch (output) {
      EnsureIdentitySuccess(:final identity) => Success<PublicIdentity>(
        identity,
      ),
      EnsureIdentityFailed(:final error) => Failure<PublicIdentity>(error),
    };
  }

  /// Libreta completa, ordenada por el repositorio.
  Future<Result<List<TrustedDevice>>> listDevices() =>
      _repository.findAll(const FindAllTrustedDevicesQuery());

  /// Sesiones de pareo no terminales.
  Future<PendingPairingsOutput> pending() =>
      _registry.pending(const ListPendingPairingInput());

  /// Inicia un pareo como iniciador y persiste si ya quedó confirmado.
  Future<PairingSessionOutput> start(StartPairingInput input) async =>
      _persistSession(await _registry.start(input));

  /// Estado actual de una sesión; persiste si está confirmada.
  Future<PairingSessionOutput> status(PairingIdInput input) async =>
      _persistSession(await _registry.status(input));

  /// Reconsulta al peer para completar la confirmación; persiste si confirmó.
  Future<PairingSessionOutput> refresh(PairingIdInput input) async =>
      _persistSession(await _registry.refresh(input));

  /// Confirma el SAS local; persiste si con eso quedó confirmada.
  Future<PairingSessionOutput> confirm(LocalConfirmPairingInput input) async =>
      _persistSession(await _registry.localConfirm(input));

  /// Rechaza la sesión sin persistir nada.
  Future<PairingSessionOutput> reject(PairingIdInput input) =>
      _registry.reject(input);

  /// Cancela la sesión sin persistir nada.
  Future<PairingSessionOutput> cancel(PairingIdInput input) =>
      _registry.cancel(input);

  /// Acepta una solicitud entrante. No persiste: faltan las confirmaciones.
  Future<ReceivePairingRequestOutput> receiveRequest(
    ReceivePairingRequestInput input,
  ) => _registry.receiveRequest(input);

  /// Procesa la confirmación del peer; persiste si quedó confirmada.
  Future<PairingConfirmOutput> receiveConfirm(
    ReceivePairingConfirmInput input,
  ) async {
    final output = await _registry.receiveConfirm(input);
    if (output is PairingConfirmFailed) return output;
    final success = output as PairingConfirmSuccess;
    final error = await _saveIfConfirmed(success.view);
    return error == null ? success : PairingConfirmFailed(error);
  }

  /// Revoca la confianza local y, best-effort, avisa al par.
  ///
  /// El registro local se borra siempre que el repositorio responda; si el
  /// `unpair` no llega al par, [TrustUnpairResult.peerNotified] queda en
  /// `false` y el borrado local igual se considera exitoso.
  Future<Result<TrustUnpairResult>> unpair(String deviceId) async {
    final PublicIdentity local;
    switch (await getIdentity()) {
      case Failure<PublicIdentity>(:final error):
        return Failure<TrustUnpairResult>(error);
      case Success<PublicIdentity>(:final value):
        local = value;
    }

    final TrustedDevice? device;
    switch (await _repository.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: deviceId),
    )) {
      case Failure<TrustedDevice?>(:final error):
        return Failure<TrustUnpairResult>(error);
      case Success<TrustedDevice?>(:final value):
        device = value;
    }
    if (device == null) {
      return const Failure<TrustUnpairResult>(
        NotFound('trusted_device_not_found'),
      );
    }

    final unsigned = TrustUnpairPayload(
      unpairId: _crypto.guidV4(),
      senderDeviceId: local.deviceId,
      senderName: local.name,
      targetDeviceId: device.deviceId,
      senderNonce: _crypto.randomBytes(32),
    );
    final List<int> signature;
    switch (await _sign(
      TrustSignedCodec.signingBytes(
        TrustOperationDomain.unpair,
        unsigned.toUnsignedMap(),
      ),
    )) {
      case Failure<List<int>>(:final error):
        return Failure<TrustUnpairResult>(error);
      case Success<List<int>>(:final value):
        signature = value;
    }
    final unpairPayload = unsigned.copyWith(signature: signature);

    final deleted = await _repository.delete(
      DeleteTrustedDeviceCommand(deviceId: device.deviceId),
    );
    if (deleted is Failure<bool>) {
      return Failure<TrustUnpairResult>(deleted.error);
    }

    final transport = device.lastTransport ?? PairingTransport.http;
    _events.publish(
      kind: TrustEventKind.unpaired,
      deviceId: device.deviceId,
      deviceName: device.label,
      transport: transport,
      message: unpairedMessage,
    );

    var peerNotified = false;
    // Best-effort: se prueban todos los transportes hasta que uno acuse
    // recibo, empezando por el último usado. El borrado local ya está hecho y
    // no depende de esta notificación.
    for (final endpoint in _candidateEndpoints(device, null)) {
      final notified = await _peerClient.sendUnpair(
        endpoint: endpoint,
        unpair: unpairPayload,
      );
      if (notified case Success<bool>(:final value)) {
        if (value) {
          peerNotified = true;
          break;
        }
      }
    }
    if (!peerNotified) {
      _logger.warning(
        'trusted_devices.unpair_notify_failed',
        'No se pudo avisar el unpair al par.',
        data: <String, Object?>{'deviceId': device.deviceId},
      );
    }

    return Success(
      TrustUnpairResult(deviceId: device.deviceId, peerNotified: peerNotified),
    );
  }

  /// Procesa un `unpair` firmado del par.
  Future<Result<bool>> receiveUnpair(TrustUnpairPayload payload) async {
    final PublicIdentity local;
    switch (await getIdentity()) {
      case Failure<PublicIdentity>(:final error):
        return Failure<bool>(error);
      case Success<PublicIdentity>(:final value):
        local = value;
    }

    if (payload.targetDeviceId != local.deviceId) {
      return const Failure<bool>(
        InvalidOperation('trusted_unpair_target_mismatch'),
      );
    }

    final TrustedDevice? device;
    switch (await _repository.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: payload.senderDeviceId),
    )) {
      case Failure<TrustedDevice?>(:final error):
        return Failure<bool>(error);
      case Success<TrustedDevice?>(:final value):
        device = value;
    }
    if (device == null) {
      return const Failure<bool>(NotFound('trusted_device_not_found'));
    }

    final verified = (await _verify(
      publicKey: device.publicKey,
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.unpair,
        payload.toUnsignedMap(),
      ),
      signature: payload.signature,
    )).fold<bool>(onSuccess: (value) => value, onFailure: (_) => false);
    if (!verified) {
      return const Failure<bool>(InvalidOperation('trusted_unpair_invalid'));
    }

    final fresh = _nonces.consume(
      scope: 'unpair:${payload.senderDeviceId}',
      nonce: base64Encode(payload.senderNonce),
    );
    if (!fresh) {
      return const Failure<bool>(InvalidOperation('trusted_unpair_replay'));
    }

    final deleted = await _repository.delete(
      DeleteTrustedDeviceCommand(deviceId: payload.senderDeviceId),
    );
    if (deleted is Failure<bool>) return Failure<bool>(deleted.error);

    _events.publish(
      kind: TrustEventKind.unpaired,
      deviceId: device.deviceId,
      deviceName: device.label,
      transport: device.lastTransport ?? PairingTransport.http,
      message: peerUnpairedMessage,
    );
    return const Success<bool>(true);
  }

  /// Verifica que un par siga presente y actualiza su último contacto.
  Future<Result<TrustPingResult>> ping(
    String deviceId, {
    PairingTransport? transport,
  }) async {
    final PublicIdentity local;
    switch (await getIdentity()) {
      case Failure<PublicIdentity>(:final error):
        return Failure<TrustPingResult>(error);
      case Success<PublicIdentity>(:final value):
        local = value;
    }

    final TrustedDevice? device;
    switch (await _repository.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: deviceId),
    )) {
      case Failure<TrustedDevice?>(:final error):
        return Failure<TrustPingResult>(error);
      case Success<TrustedDevice?>(:final value):
        device = value;
    }
    if (device == null) {
      return const Failure<TrustPingResult>(
        NotFound('trusted_device_not_found'),
      );
    }

    final candidates = _candidateEndpoints(device, transport);
    if (candidates.isEmpty) {
      return const Failure<TrustPingResult>(
        InvalidOperation('trusted_endpoint_missing'),
      );
    }

    AppError? lastError;
    TrustPingAttempt? lastAttempt;
    for (final endpoint in candidates) {
      // Cada intento lleva su propio pingId/nonce: un pong de un intento
      // anterior no puede validar este.
      final pingId = _crypto.guidV4();
      final unsigned = TrustPingPayload(
        pingId: pingId,
        senderDeviceId: local.deviceId,
        senderName: local.name,
        senderNonce: _crypto.randomBytes(32),
        transport: endpoint.transport,
      );
      final signed = await _sign(
        TrustSignedCodec.signingBytes(
          TrustOperationDomain.ping,
          unsigned.toUnsignedMap(),
        ),
      );
      if (signed case Failure<List<int>>(:final error)) {
        lastError = error;
        lastAttempt = _pingAttempt(endpoint, error);
        break;
      }
      final signature = (signed as Success<List<int>>).value;

      final pingPayload = unsigned.copyWith(signature: signature);
      final stopwatch = Stopwatch()..start();
      final sent = await _peerClient.sendPing(
        endpoint: endpoint,
        ping: pingPayload,
      );

      if (sent case Failure<TrustPongPayload>(:final error)) {
        lastError = error;
        lastAttempt = _pingAttempt(endpoint, error);
        if (_isTransportFailure(error)) {
          // El endpoint no es alcanzable: probar el siguiente candidato.
          continue;
        }
        _events.publish(
          kind: TrustEventKind.error,
          deviceId: device.deviceId,
          deviceName: device.label,
          transport: endpoint.transport,
          message: _pingFailureMessage(lastAttempt),
        );
        return Failure<TrustPingResult>(error);
      }
      final pong = (sent as Success<TrustPongPayload>).value;

      final invalid = await _validatePong(device, endpoint, pingId, pong);
      if (invalid != null) {
        _events.publish(
          kind: TrustEventKind.error,
          deviceId: device.deviceId,
          deviceName: device.label,
          transport: endpoint.transport,
          message: pongInvalidMessage,
        );
        return Failure<TrustPingResult>(invalid);
      }
      stopwatch.stop();

      // `pingSent` se publica una sola vez, con el transporte que respondió.
      _events.publish(
        kind: TrustEventKind.pingSent,
        deviceId: device.deviceId,
        deviceName: device.label,
        transport: endpoint.transport,
        message: pingMessage,
      );

      final updated = _touch(
        device,
        at: _now(),
        transport: endpoint.transport,
        endpoint: endpoint,
      );
      final saved = await _repository.save(
        SaveTrustedDeviceCommand(device: updated),
      );
      if (saved is Failure<bool>) {
        _logger.error(
          'trusted_devices.ping_save_failed',
          'No se pudo actualizar el último contacto del dispositivo.',
          data: <String, Object?>{
            'deviceId': device.deviceId,
            'code': saved.error.code,
          },
        );
      }

      _events.publish(
        kind: TrustEventKind.pongReceived,
        deviceId: updated.deviceId,
        deviceName: updated.label,
        transport: endpoint.transport,
        message: pongMessage,
      );
      return Success(
        TrustPingResult(
          pingId: pingId,
          pong: pong,
          latency: stopwatch.elapsed,
          device: updated,
          lastAttempt: _pingAttempt(endpoint, null),
        ),
      );
    }

    // Ningún candidato respondió: un solo evento de error, sin ruido por
    // intento, con el último endpoint probado.
    final attempt = lastAttempt;
    _events.publish(
      kind: TrustEventKind.error,
      deviceId: device.deviceId,
      deviceName: device.label,
      transport: attempt?.transport ?? PairingTransport.http,
      message: _pingFailureMessage(attempt),
    );
    return Failure<TrustPingResult>(
      lastError ?? const CouldNotExecute('trusted_ping_failed'),
    );
  }

  static TrustPingAttempt _pingAttempt(
    TrustedEndpoint endpoint,
    AppError? error,
  ) => TrustPingAttempt(
    transport: endpoint.transport,
    host: endpoint.host,
    port: endpoint.port,
    errorCode: error?.code,
  );

  static String _pingFailureMessage(TrustPingAttempt? attempt) {
    if (attempt == null) return pingFailedMessage;
    final code = attempt.errorCode;
    return code == null ? attempt.describe() : '${attempt.describe()} ($code)';
  }

  /// Responde a un `ping` firmado del par con un `pong` firmado.
  Future<Result<TrustPongPayload>> receivePing(TrustPingPayload payload) async {
    final PublicIdentity local;
    switch (await getIdentity()) {
      case Failure<PublicIdentity>(:final error):
        return Failure<TrustPongPayload>(error);
      case Success<PublicIdentity>(:final value):
        local = value;
    }

    final TrustedDevice? device;
    switch (await _repository.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: payload.senderDeviceId),
    )) {
      case Failure<TrustedDevice?>(:final error):
        return Failure<TrustPongPayload>(error);
      case Success<TrustedDevice?>(:final value):
        device = value;
    }
    if (device == null) {
      return const Failure<TrustPongPayload>(
        NotFound('trusted_device_not_found'),
      );
    }

    final verified = (await _verify(
      publicKey: device.publicKey,
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.ping,
        payload.toUnsignedMap(),
      ),
      signature: payload.signature,
    )).fold<bool>(onSuccess: (value) => value, onFailure: (_) => false);
    if (!verified) {
      return const Failure<TrustPongPayload>(
        InvalidOperation('trusted_ping_invalid'),
      );
    }

    final fresh = _nonces.consume(
      scope: 'ping:${payload.senderDeviceId}',
      nonce: base64Encode(payload.senderNonce),
    );
    if (!fresh) {
      return const Failure<TrustPongPayload>(
        InvalidOperation('trusted_ping_replay'),
      );
    }

    final unsigned = TrustPongPayload(
      pingId: payload.pingId,
      responderDeviceId: local.deviceId,
      responderName: local.name,
      responderNonce: _crypto.randomBytes(32),
      transport: payload.transport,
    );
    final List<int> signature;
    switch (await _sign(
      TrustSignedCodec.signingBytes(
        TrustOperationDomain.pong,
        unsigned.toUnsignedMap(),
      ),
    )) {
      case Failure<List<int>>(:final error):
        return Failure<TrustPongPayload>(error);
      case Success<List<int>>(:final value):
        signature = value;
    }
    final pong = unsigned.copyWith(signature: signature);

    final updated = _touch(device, at: _now(), transport: payload.transport);
    final saved = await _repository.save(
      SaveTrustedDeviceCommand(device: updated),
    );
    if (saved is Failure<bool>) {
      _logger.error(
        'trusted_devices.ping_received_save_failed',
        'No se pudo actualizar el último contacto del dispositivo.',
        data: <String, Object?>{
          'deviceId': device.deviceId,
          'code': saved.error.code,
        },
      );
    }

    _events.publish(
      kind: TrustEventKind.pingReceived,
      deviceId: updated.deviceId,
      deviceName: updated.label,
      transport: payload.transport,
      message: pingMessage,
    );
    _events.publish(
      kind: TrustEventKind.pongSent,
      deviceId: updated.deviceId,
      deviceName: updated.label,
      transport: payload.transport,
      message: pongSentMessage,
    );
    return Success(pong);
  }

  /// Eventos retenidos con `id > [since]`; `null` devuelve todos.
  List<TrustEvent> eventsSince(int? since) => _events.since(since);

  Future<PairingSessionOutput> _persistSession(
    PairingSessionOutput output,
  ) async {
    if (output is PairingSessionFailed) return output;
    final success = output as PairingSessionSuccess;
    final error = await _saveIfConfirmed(success.view);
    return error == null ? success : PairingSessionFailed(error);
  }

  /// Persiste el par de [view] si la sesión está confirmada.
  ///
  /// Idempotente por `pairingId`: un reintento de `status`/`refresh` no vuelve
  /// a escribir ni a publicar `paired`. Si `save` falla no se marca como
  /// completado, así un reintento posterior puede guardar.
  Future<AppError?> _saveIfConfirmed(PairingSessionView view) async {
    if (view.phase != PairingPhase.confirmed) return null;
    if (_completedPairings.contains(view.pairingId)) return null;

    final found = await _repository.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: view.peerDeviceId),
    );
    if (found is Failure<TrustedDevice?>) return found.error;
    final existing = (found as Success<TrustedDevice?>).value;

    final seenAt = _now();
    final preferred = _pairingEndpoint(view);
    final endpoints = _endpointsWithPreferred(view.peerEndpoints, preferred);
    final label = _labelFor(view.peerName);
    final device = TrustedDevice(
      id: view.peerDeviceId,
      deviceId: view.peerDeviceId,
      label: label,
      fingerprint: view.peerFingerprint,
      transport: _trustTransport(view.transport),
      pairedAt: existing?.pairedAt ?? seenAt,
      lastSeenAt: seenAt,
      address: preferred?.host,
      port: preferred?.port,
      publicKey: view.peerPublicKey,
      endpoints: endpoints,
      lastTransport: view.transport,
      // El rol declarado por el peer en esta sesión manda, incluso si el
      // registro ya existía.
      role: view.peerRole,
    );

    final saved = await _repository.save(
      SaveTrustedDeviceCommand(device: device),
    );
    if (saved is Failure<bool>) {
      _logger.error(
        'trusted_devices.pair_save_failed',
        'No se pudo guardar el dispositivo de confianza.',
        data: <String, Object?>{
          'deviceId': view.peerDeviceId,
          'code': saved.error.code,
        },
      );
      return saved.error;
    }

    _completedPairings.add(view.pairingId);
    _events.publish(
      kind: TrustEventKind.paired,
      deviceId: view.peerDeviceId,
      deviceName: label,
      transport: view.transport,
      message: pairedMessage,
    );
    _logger.info(
      'trusted_devices.paired',
      'Dispositivo de confianza vinculado.',
      data: <String, Object?>{
        'deviceId': view.peerDeviceId,
        'transport': view.transport.wireName,
      },
    );
    return null;
  }

  /// Valida el `pong` contra el `ping` enviado; `null` si es correcto.
  Future<AppError?> _validatePong(
    TrustedDevice device,
    TrustedEndpoint endpoint,
    String pingId,
    TrustPongPayload pong,
  ) async {
    if (pong.pingId != pingId ||
        pong.responderDeviceId != device.deviceId ||
        pong.transport != endpoint.transport) {
      return const InvalidOperation('trusted_pong_invalid');
    }

    final verified = (await _verify(
      publicKey: device.publicKey,
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.pong,
        pong.toUnsignedMap(),
      ),
      signature: pong.signature,
    )).fold<bool>(onSuccess: (value) => value, onFailure: (_) => false);
    if (!verified) {
      return const InvalidOperation('trusted_pong_invalid');
    }

    final fresh = _nonces.consume(
      scope: 'pong:${device.deviceId}',
      nonce: base64Encode(pong.responderNonce),
    );
    if (!fresh) return const InvalidOperation('trusted_pong_replay');
    return null;
  }

  Future<Result<List<int>>> _sign(List<int> message) async {
    final output = await _identity.sign(SignIdentityInput(message: message));
    return switch (output) {
      SignIdentitySuccess(:final signature) => Success<List<int>>(signature),
      SignIdentityFailed(:final error) => Failure<List<int>>(error),
    };
  }

  Future<Result<bool>> _verify({
    required List<int> publicKey,
    required List<int> message,
    required List<int>? signature,
  }) async {
    final value = signature;
    if (value == null) return const Success<bool>(false);
    final output = await _identity.verify(
      VerifyIdentityInput(
        publicKey: publicKey,
        message: message,
        signature: value,
      ),
    );
    return switch (output) {
      VerifyIdentitySuccess(:final valid) => Success<bool>(valid),
      VerifyIdentityFailed(:final error) => Failure<bool>(error),
    };
  }

  /// Candidatos ordenados y deduplicados para llegar al par.
  ///
  /// Con [preferred] explícito solo se proponen endpoints de ese transporte: un
  /// ping HTTP no intenta Bluetooth ni al revés. El orden es: directo de pareo,
  /// `lastOkAt` más reciente, puerto de confianza y resto. Se reservan el
  /// directo y los `lastOkAt`; si el cupo dejó afuera endpoints del puerto de
  /// confianza, se agregan hasta [_maxTrustPortFallbacks] para no fallar sin
  /// probar el 8768.
  List<TrustedEndpoint> _candidateEndpoints(
    TrustedDevice device,
    PairingTransport? preferred,
  ) {
    final transports = _transportOrder(device, preferred);
    final directs = <TrustedEndpoint>[];
    final saved = <TrustedEndpoint>[];
    for (final transport in transports) {
      final direct = _directEndpoint(device, transport);
      if (direct != null) directs.add(direct);
      for (final endpoint in device.endpoints) {
        if (endpoint.transport == transport && _isUsable(endpoint)) {
          saved.add(endpoint);
        }
      }
    }

    final directKeys = <String>{
      for (final endpoint in directs) _endpointKey(endpoint),
    };
    final unique = _dedupeEndpoints(<TrustedEndpoint>[...directs, ...saved]);
    final savedOnly = <TrustedEndpoint>[
      for (final endpoint in unique)
        if (!directKeys.contains(_endpointKey(endpoint))) endpoint,
    ]..sort(_compareEndpoints);

    final lastOk = <TrustedEndpoint>[
      for (final endpoint in savedOnly)
        if (endpoint.lastOkAt != null) endpoint,
    ];
    final trustPort = <TrustedEndpoint>[
      for (final endpoint in savedOnly)
        if (endpoint.lastOkAt == null && _hasTrustPort(endpoint)) endpoint,
    ];
    final rest = <TrustedEndpoint>[];
    for (final transport in transports) {
      final group = <TrustedEndpoint>[
        for (final endpoint in savedOnly)
          if (endpoint.transport == transport &&
              endpoint.lastOkAt == null &&
              !_hasTrustPort(endpoint))
            endpoint,
      ]..sort(_compareEndpoints);
      rest.addAll(group);
    }

    final ordered = <TrustedEndpoint>[
      ...directs,
      ...lastOk,
      ...trustPort,
      ...rest,
    ];
    if (ordered.isEmpty) return _fallbackEndpoints(device, preferred);

    final required = directs.length + lastOk.length;
    final cap = required <= _maxCandidates
        ? _maxCandidates
        : (required > _maxCandidatesCeiling ? _maxCandidatesCeiling : required);
    final candidates = ordered.take(cap).toList(growable: true);

    final seen = <String>{
      for (final endpoint in candidates) _endpointKey(endpoint),
    };
    var extra = 0;
    for (final endpoint in trustPort) {
      if (extra >= _maxTrustPortFallbacks) break;
      if (!seen.add(_endpointKey(endpoint))) continue;
      candidates.add(endpoint);
      extra++;
    }
    return candidates;
  }

  /// Orden de transportes a probar; con [preferred] explícito, solo ese.
  List<PairingTransport> _transportOrder(
    TrustedDevice device,
    PairingTransport? preferred,
  ) {
    if (preferred != null) return <PairingTransport>[preferred];
    final last = device.lastTransport;
    return <PairingTransport>[
      ?last,
      for (final transport in PairingTransport.values)
        if (transport != last) transport,
    ];
  }

  /// Endpoint directo de pareo para [transport], si `address`/`port` lo
  /// permiten y el dispositivo se vinculó por ese transporte.
  TrustedEndpoint? _directEndpoint(
    TrustedDevice device,
    PairingTransport transport,
  ) {
    final address = device.address?.trim();
    if (address == null || address.isEmpty) return null;
    switch (transport) {
      case PairingTransport.http:
        if (device.transport != TrustTransport.http) return null;
        final port = device.port;
        if (port == null || port < 1 || port > 65535) return null;
        return TrustedEndpoint(
          transport: transport,
          host: address,
          port: port,
          priority: -1,
        );
      case PairingTransport.bt:
        if (device.transport != TrustTransport.bluetooth) return null;
        return TrustedEndpoint(
          transport: transport,
          host: address,
          priority: -1,
        );
    }
  }

  /// Fallback por `address`/`port` con el transporte pedido o el último usado.
  List<TrustedEndpoint> _fallbackEndpoints(
    TrustedDevice device,
    PairingTransport? preferred,
  ) {
    final address = device.address?.trim();
    if (address == null || address.isEmpty) return const <TrustedEndpoint>[];
    final transport =
        preferred ?? device.lastTransport ?? PairingTransport.http;
    if (transport == PairingTransport.http) {
      final port = device.port;
      if (port == null || port < 1 || port > 65535) {
        return const <TrustedEndpoint>[];
      }
      return <TrustedEndpoint>[
        TrustedEndpoint(transport: transport, host: address, port: port),
      ];
    }
    return <TrustedEndpoint>[
      TrustedEndpoint(transport: transport, host: address),
    ];
  }

  /// `lastOkAt` más reciente primero, luego puerto de confianza, después
  /// `priority` y por último host/puerto.
  static int _compareEndpoints(TrustedEndpoint left, TrustedEndpoint right) {
    final leftOk = left.lastOkAt;
    final rightOk = right.lastOkAt;
    if ((leftOk != null) != (rightOk != null)) {
      return leftOk != null ? -1 : 1;
    }
    if (leftOk != null && rightOk != null) {
      final byOk = rightOk.compareTo(leftOk);
      if (byOk != 0) return byOk;
    }

    final leftTrust = _hasTrustPort(left);
    final rightTrust = _hasTrustPort(right);
    if (leftTrust != rightTrust) return leftTrust ? -1 : 1;

    final leftPriority = left.priority;
    final rightPriority = right.priority;
    if (leftPriority != rightPriority) {
      if (leftPriority == null) return 1;
      if (rightPriority == null) return -1;
      final byPriority = leftPriority.compareTo(rightPriority);
      if (byPriority != 0) return byPriority;
    }

    final byHost = left.host.compareTo(right.host);
    if (byHost != 0) return byHost;
    return (left.port ?? 0).compareTo(right.port ?? 0);
  }

  static bool _hasTrustPort(TrustedEndpoint endpoint) =>
      endpoint.transport == PairingTransport.http &&
      endpoint.port == TrustedEndpoint.defaultTrustPort;

  static List<TrustedEndpoint> _dedupeEndpoints(
    List<TrustedEndpoint> endpoints,
  ) {
    final seen = <String>{};
    final unique = <TrustedEndpoint>[];
    for (final endpoint in endpoints) {
      if (seen.add(_endpointKey(endpoint))) unique.add(endpoint);
    }
    return unique;
  }

  static String _endpointKey(TrustedEndpoint endpoint) =>
      endpoint.transport == PairingTransport.http
      ? 'http|${endpoint.host}:${endpoint.port}'
      : 'bt|${endpoint.host}';

  static bool _isTransportFailure(AppError error) {
    if (error is CouldNotExecute) return true;
    final code = error.code;
    return code == 'trust_http_unreachable' ||
        code.contains('timeout') ||
        code.contains('socket');
  }

  bool _isUsable(TrustedEndpoint endpoint) =>
      endpoint.transport != PairingTransport.http || endpoint.port != null;

  /// Devuelve [device] con el último contacto y transporte actualizados.
  ///
  /// Cuando [endpoint] responde, marca su `lastOkAt` y lo deja primero en
  /// `endpoints`; también mueve `address`/`port` para que el próximo ping vaya
  /// directo a ese endpoint.
  TrustedDevice _touch(
    TrustedDevice device, {
    required DateTime at,
    required PairingTransport transport,
    TrustedEndpoint? endpoint,
  }) {
    var endpoints = device.endpoints;
    var address = device.address;
    var port = device.port;
    if (endpoint != null) {
      final updated = <TrustedEndpoint>[];
      var found = false;
      for (final item in device.endpoints) {
        if (_sameEndpoint(item, endpoint)) {
          updated.add(item.markOk(at));
          found = true;
        } else {
          updated.add(item);
        }
      }
      if (!found) updated.insert(0, endpoint.markOk(at));
      endpoints = updated;
      address = endpoint.host;
      port = endpoint.transport == PairingTransport.http ? endpoint.port : null;
    }
    return TrustedDevice(
      id: device.id,
      deviceId: device.deviceId,
      label: device.label,
      fingerprint: device.fingerprint,
      transport: device.transport,
      pairedAt: device.pairedAt,
      lastSeenAt: at,
      address: address,
      port: port,
      publicKey: device.publicKey,
      endpoints: endpoints,
      lastTransport: transport,
      role: device.role,
    );
  }

  String _labelFor(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? defaultLabel : trimmed;
  }

  TrustTransport _trustTransport(PairingTransport transport) =>
      transport == PairingTransport.http
      ? TrustTransport.http
      : TrustTransport.bluetooth;

  /// Endpoint preferido para guardar `address`/`port` tras un pareo.
  ///
  /// Usa el host que el operador eligió para iniciar la sesión
  /// ([PairingSessionView.requestEndpoint]). Si no está disponible, prefiere
  /// el endpoint del peer en el puerto de confianza y, si tampoco hay, el
  /// orden determinista de [_compareEndpoints].
  TrustedEndpoint? _pairingEndpoint(PairingSessionView view) {
    final request = view.requestEndpoint;
    if (request != null && request.transport == view.transport) return request;

    final sameTransport = <TrustedEndpoint>[
      for (final endpoint in view.peerEndpoints)
        if (endpoint.transport == view.transport) endpoint,
    ];
    if (sameTransport.isEmpty) return _addressEndpoint(view.peerEndpoints);

    final trustPort = <TrustedEndpoint>[
      for (final endpoint in sameTransport)
        if (_hasTrustPort(endpoint)) endpoint,
    ];
    final pool = trustPort.isEmpty ? sameTransport : trustPort;
    pool.sort(_compareEndpoints);
    return pool.first;
  }

  /// Coloca [preferred] primero y deduplica el resto de los endpoints.
  static List<TrustedEndpoint> _endpointsWithPreferred(
    List<TrustedEndpoint> endpoints,
    TrustedEndpoint? preferred,
  ) {
    if (preferred == null) return endpoints;
    final ordered = <TrustedEndpoint>[preferred];
    for (final endpoint in endpoints) {
      if (!_sameEndpoint(endpoint, preferred)) ordered.add(endpoint);
    }
    return _dedupeEndpoints(ordered);
  }

  static bool _sameEndpoint(TrustedEndpoint left, TrustedEndpoint right) =>
      left.transport == right.transport &&
      left.host == right.host &&
      left.port == right.port;

  /// Primer endpoint HTTP si existe; si no, el primero disponible.
  TrustedEndpoint? _addressEndpoint(List<TrustedEndpoint> endpoints) {
    for (final endpoint in endpoints) {
      if (endpoint.transport == PairingTransport.http) return endpoint;
    }
    return endpoints.isEmpty ? null : endpoints.first;
  }
}
