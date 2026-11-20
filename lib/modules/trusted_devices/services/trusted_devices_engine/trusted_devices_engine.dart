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
  static const String unpairedMessage = 'Dispositivo desparejado';
  static const String peerUnpairedMessage = 'El par te desparejó';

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
    final endpoint = _pickEndpoint(device, device.lastTransport);
    if (endpoint != null) {
      final notified = await _peerClient.sendUnpair(
        endpoint: endpoint,
        unpair: unpairPayload,
      );
      if (notified case Success<bool>(:final value)) {
        peerNotified = value;
      } else {
        _logger.warning(
          'trusted_devices.unpair_notify_failed',
          'No se pudo avisar el unpair al par.',
          data: <String, Object?>{'deviceId': device.deviceId},
        );
      }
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

    final endpoint = _pickEndpoint(device, transport);
    if (endpoint == null) {
      return const Failure<TrustPingResult>(
        InvalidOperation('trusted_endpoint_missing'),
      );
    }

    final pingId = _crypto.guidV4();
    final unsigned = TrustPingPayload(
      pingId: pingId,
      senderDeviceId: local.deviceId,
      senderName: local.name,
      senderNonce: _crypto.randomBytes(32),
      transport: endpoint.transport,
    );
    final List<int> signature;
    switch (await _sign(
      TrustSignedCodec.signingBytes(
        TrustOperationDomain.ping,
        unsigned.toUnsignedMap(),
      ),
    )) {
      case Failure<List<int>>(:final error):
        return Failure<TrustPingResult>(error);
      case Success<List<int>>(:final value):
        signature = value;
    }
    final pingPayload = unsigned.copyWith(signature: signature);

    _events.publish(
      kind: TrustEventKind.pingSent,
      deviceId: device.deviceId,
      deviceName: device.label,
      transport: endpoint.transport,
      message: pingMessage,
    );

    final stopwatch = Stopwatch()..start();
    final sent = await _peerClient.sendPing(
      endpoint: endpoint,
      ping: pingPayload,
    );
    final TrustPongPayload pong;
    switch (sent) {
      case Failure<TrustPongPayload>(:final error):
        _events.publish(
          kind: TrustEventKind.error,
          deviceId: device.deviceId,
          deviceName: device.label,
          transport: endpoint.transport,
          message: pingFailedMessage,
        );
        return Failure<TrustPingResult>(error);
      case Success<TrustPongPayload>(:final value):
        pong = value;
    }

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

    final updated = _touch(device, at: _now(), transport: endpoint.transport);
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
      ),
    );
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
    final endpoints = view.peerEndpoints;
    final preferred = _addressEndpoint(endpoints);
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

  /// Elige el endpoint a usar desde [preferred], el último transporte, HTTP o
  /// el primero disponible; cae a `address`/`port` si la lista está vacía.
  TrustedEndpoint? _pickEndpoint(
    TrustedDevice device,
    PairingTransport? preferred,
  ) {
    final endpoints = device.endpoints;
    if (preferred != null) {
      for (final endpoint in endpoints) {
        if (endpoint.transport == preferred && _isUsable(endpoint)) {
          return endpoint;
        }
      }
    }

    final lastTransport = device.lastTransport;
    if (lastTransport != null && lastTransport != preferred) {
      for (final endpoint in endpoints) {
        if (endpoint.transport == lastTransport && _isUsable(endpoint)) {
          return endpoint;
        }
      }
    }

    for (final endpoint in endpoints) {
      if (endpoint.transport == PairingTransport.http &&
          endpoint.port != null) {
        return endpoint;
      }
    }
    if (endpoints.isNotEmpty) return endpoints.first;

    final address = device.address;
    if (address == null || address.isEmpty) return null;
    final transport = device.lastTransport ?? PairingTransport.http;
    if (transport == PairingTransport.http) {
      final port = device.port;
      if (port == null) return null;
      return TrustedEndpoint(transport: transport, host: address, port: port);
    }
    return TrustedEndpoint(transport: transport, host: address);
  }

  bool _isUsable(TrustedEndpoint endpoint) =>
      endpoint.transport != PairingTransport.http || endpoint.port != null;

  /// Devuelve [device] con el último contacto y transporte actualizados.
  TrustedDevice _touch(
    TrustedDevice device, {
    required DateTime at,
    required PairingTransport transport,
  }) => TrustedDevice(
    id: device.id,
    deviceId: device.deviceId,
    label: device.label,
    fingerprint: device.fingerprint,
    transport: device.transport,
    pairedAt: device.pairedAt,
    lastSeenAt: at,
    address: device.address,
    port: device.port,
    publicKey: device.publicKey,
    endpoints: device.endpoints,
    lastTransport: transport,
  );

  String _labelFor(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? defaultLabel : trimmed;
  }

  TrustTransport _trustTransport(PairingTransport transport) =>
      transport == PairingTransport.http
      ? TrustTransport.http
      : TrustTransport.bluetooth;

  /// Primer endpoint HTTP si existe; si no, el primero disponible.
  TrustedEndpoint? _addressEndpoint(List<TrustedEndpoint> endpoints) {
    for (final endpoint in endpoints) {
      if (endpoint.transport == PairingTransport.http) return endpoint;
    }
    return endpoints.isEmpty ? null : endpoints.first;
  }
}
