// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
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
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/i_nonce_store.dart';

/// Aprovisionamiento cifrado de WiFi y Bluetooth sobre el protocolo de
/// confianza.
///
/// El servicio mantiene dos registros efímeros en memoria:
///
/// * salientes: pedido firmado, digest del wire, clave privada X25519 efímera,
///   endpoint, transporte, dispositivo, kinds y vencimiento;
/// * entrantes: pedido verificado, digest, transporte, dispositivo,
///   `receivedAt`, vencimiento y la respuesta firmada cuando exista.
///
/// Nunca persiste secretos, nunca loguea PSK, plaintext, secreto compartido,
/// claves privadas ni ciphertext. Los datos sensibles solo salen cifrados con
/// AES-256-GCM. No importa Flutter ni abre I/O propio.
final class TrustProvisioningService implements ITrustProvisioningService {
  TrustProvisioningService({
    required ITrustedDevicesRepository devices,
    required ITrustedIdentityService identity,
    required ICryptoEngine crypto,
    required INonceStore nonces,
    required IProvisioningPeerClient peerClient,
    required TrustEventBus events,
    DateTime Function()? now,
    this.requestTtl = const Duration(seconds: 120),
    this.pendingTtl = const Duration(minutes: 10),
    IAppLogger logger = const NoopAppLogger(),
  }) : _devices = devices,
       _identity = identity,
       _crypto = crypto,
       _nonces = nonces,
       _peerClient = peerClient,
       _events = events,
       _now = now ?? DateTime.now,
       _logger = logger;

  static const String requestedMessage = 'Aprovisionamiento pedido';
  static const String preparedMessage = 'Aprovisionamiento preparado';
  static const String rejectedMessage = 'Aprovisionamiento rechazado';
  static const String receivedMessage = 'Aprovisionamiento recibido';

  /// Prefijo del `info` de HKDF; separa esta derivación de cualquier otra.
  static const String keyInfoPrefix = 'DD-PROVISION-KEY-v1';

  static const int _nonceLength = 32;
  static const int _aeadNonceLength = 12;
  static const int _keyLength = 32;
  static const int _publicKeyLength = 32;

  /// Vida de un pedido saliente desde su creación.
  final Duration requestTtl;

  /// Vida de un pedido entrante desde que se recibió; da margen para que el
  /// solicitante lea la respuesta antes de purgarla.
  final Duration pendingTtl;

  final ITrustedDevicesRepository _devices;
  final ITrustedIdentityService _identity;
  final ICryptoEngine _crypto;
  final INonceStore _nonces;
  final IProvisioningPeerClient _peerClient;
  final TrustEventBus _events;
  final DateTime Function() _now;
  final IAppLogger _logger;

  final Map<String, _OutboundProvisioning> _outbound =
      <String, _OutboundProvisioning>{};
  final Map<String, _InboundProvisioning> _inbound =
      <String, _InboundProvisioning>{};

  @override
  Future<Result<ProvisioningRequestView>> requestProvisioning({
    required String deviceId,
    required List<ProvisioningKind> kinds,
    PairingTransport? transport,
  }) async {
    final normalized = _normalizeKinds(kinds);
    if (normalized == null) {
      return _failure(TrustProvisioningErrorCodes.invalid);
    }
    if (normalized.isEmpty) {
      return _failure(TrustProvisioningErrorCodes.empty);
    }

    _purgeOutbound();

    final found = await _devices.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: deviceId),
    );
    if (found is Failure<TrustedDevice?>) return Failure(found.error);
    final device = (found as Success<TrustedDevice?>).value;
    if (device == null) {
      return _failure(
        TrustProvisioningErrorCodes.deviceNotFound,
        notFound: true,
      );
    }

    final endpoint = _selectEndpoint(device, transport);
    if (endpoint == null) {
      return _failure(TrustProvisioningErrorCodes.endpointMissing);
    }

    final local = await _localIdentity();
    if (local is Failure<PublicIdentity>) return Failure(local.error);
    final identity = (local as Success<PublicIdentity>).value;

    final ephemeral = await _crypto.generateX25519KeyPair();
    final provisioningId = _crypto.guidV4();
    final unsigned = TrustProvisioningRequestPayload(
      provisioningId: provisioningId,
      requesterDeviceId: identity.deviceId,
      requesterName: identity.name,
      kinds: normalized,
      requesterEphemeralPublicKey: ephemeral.publicKey,
      requesterNonce: _crypto.randomBytes(_nonceLength),
      expiresAt: _now().add(requestTtl),
    );

    final signed = await _sign(
      TrustSignedCodec.signingBytes(
        TrustOperationDomain.provisioningRequest,
        unsigned.toUnsignedMap(),
      ),
    );
    if (signed is Failure<List<int>>) return Failure(signed.error);
    final request = unsigned.copyWith(
      signature: (signed as Success<List<int>>).value,
    );

    final digest = _sha256(TrustSignedCodec.encode(request.toMap()));
    _outbound[provisioningId] = _OutboundProvisioning(
      request: request,
      digest: digest,
      privateKey: ephemeral.privateKey,
      endpoint: endpoint,
      deviceId: device.deviceId,
      deviceName: device.label,
      devicePublicKey: device.publicKey,
      kinds: normalized,
      expiresAt: request.expiresAt,
    );

    final sent = await _peerClient.sendRequest(
      endpoint: endpoint,
      request: request,
    );
    if (sent is Failure<void>) {
      // Un pedido que no salió no tiene respuesta posible: se descarta para no
      // retener la clave efímera. El operador debe iniciar un pedido nuevo.
      _outbound.remove(provisioningId);
      return Failure(sent.error);
    }

    _events.publish(
      kind: TrustEventKind.provisioningRequested,
      deviceId: device.deviceId,
      deviceName: device.label,
      transport: endpoint.transport,
      message: requestedMessage,
    );
    _logger.info(
      'trust_provisioning.requested',
      requestedMessage,
      data: <String, Object?>{
        'deviceId': device.deviceId,
        'provisioningId': provisioningId,
        'kinds': _wireNames(normalized),
        'transport': endpoint.transport.wireName,
      },
    );

    return Success(
      ProvisioningRequestView(
        provisioningId: provisioningId,
        deviceId: device.deviceId,
        deviceName: device.label,
        kinds: normalized,
        expiresAt: request.expiresAt,
        transport: endpoint.transport,
      ),
    );
  }

  @override
  Future<Result<ProvisioningPendingView>> receiveRequest({
    required TrustProvisioningRequestPayload request,
    required PairingTransport transport,
  }) async {
    _purgeInbound();

    final existing = _inbound[request.provisioningId];
    if (existing != null) {
      if (!existing.expiresAt.isAfter(_now())) {
        _inbound.remove(request.provisioningId);
        return _failure(TrustProvisioningErrorCodes.expired);
      }
      if (existing.request == request) {
        return Success(existing.pendingView);
      }
      // Mismo id con contenido distinto: no se reemplaza una entrada viva.
      return _failure(TrustProvisioningErrorCodes.invalid);
    }

    final found = await _devices.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: request.requesterDeviceId),
    );
    if (found is Failure<TrustedDevice?>) return Failure(found.error);
    final device = (found as Success<TrustedDevice?>).value;
    if (device == null) {
      return _failure(
        TrustProvisioningErrorCodes.deviceNotFound,
        notFound: true,
      );
    }

    final verified = await _verify(
      publicKey: device.publicKey,
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.provisioningRequest,
        request.toUnsignedMap(),
      ),
      signature: request.signature,
    );
    if (verified is Failure<bool>) return Failure(verified.error);
    if (!(verified as Success<bool>).value) {
      return _failure(TrustProvisioningErrorCodes.signatureInvalid);
    }

    if (!request.expiresAt.isAfter(_now())) {
      return _failure(TrustProvisioningErrorCodes.expired);
    }

    final fresh = _nonces.consume(
      scope: 'provisioning:${request.requesterDeviceId}',
      nonce: base64Encode(request.requesterNonce),
    );
    if (!fresh) {
      return _failure(TrustProvisioningErrorCodes.replay);
    }

    final digest = _sha256(TrustSignedCodec.encode(request.toMap()));
    final entry = _InboundProvisioning(
      request: request,
      digest: digest,
      device: device,
      transport: transport,
      receivedAt: _now(),
      expiresAt: request.expiresAt,
    );
    _inbound[request.provisioningId] = entry;

    _events.publish(
      kind: TrustEventKind.provisioningReceived,
      deviceId: request.requesterDeviceId,
      deviceName: entry.deviceName,
      transport: transport,
      message: receivedMessage,
    );
    _logger.info(
      'trust_provisioning.received',
      receivedMessage,
      data: <String, Object?>{
        'deviceId': request.requesterDeviceId,
        'provisioningId': request.provisioningId,
        'kinds': _wireNames(request.kinds),
        'transport': transport.wireName,
      },
    );

    return Success(entry.pendingView);
  }

  @override
  Future<Result<List<ProvisioningPendingView>>> pendingRequests() async {
    _purgeInbound(dropExpiredRequests: true);
    final now = _now();
    final views =
        <ProvisioningPendingView>[
          for (final entry in _inbound.values)
            if (entry.response == null && entry.expiresAt.isAfter(now))
              entry.pendingView,
        ]..sort((left, right) {
          final byReceived = right.receivedAt.compareTo(left.receivedAt);
          return byReceived != 0
              ? byReceived
              : left.provisioningId.compareTo(right.provisioningId);
        });
    return Success(List<ProvisioningPendingView>.unmodifiable(views));
  }

  @override
  Future<Result<ProvisioningResponseView>> confirmRequest({
    required String provisioningId,
    required TrustProvisioningData data,
  }) async {
    _purgeInbound();

    final entry = _inbound[provisioningId];
    if (entry == null) {
      return _failure(TrustProvisioningErrorCodes.notFound, notFound: true);
    }
    if (!entry.expiresAt.isAfter(_now())) {
      _inbound.remove(provisioningId);
      return _failure(TrustProvisioningErrorCodes.expired);
    }
    final existing = entry.response;
    if (existing != null) {
      return Success(_responseView(existing));
    }

    final provided = _providedKinds(entry.request.kinds, data.kinds);
    if (provided == null) {
      return _failure(TrustProvisioningErrorCodes.unknownKind);
    }
    if (provided.isEmpty) {
      return _failure(TrustProvisioningErrorCodes.empty);
    }
    final missing = <ProvisioningKind>[
      for (final kind in entry.request.kinds)
        if (!provided.contains(kind)) kind,
    ];

    final local = await _localIdentity();
    if (local is Failure<PublicIdentity>) return Failure(local.error);
    final identity = (local as Success<PublicIdentity>).value;

    final ephemeral = await _crypto.generateX25519KeyPair();
    final responderNonce = _crypto.randomBytes(_nonceLength);
    final shared = await _crypto.x25519SharedSecret(
      privateKey: ephemeral.privateKey,
      peerPublicKey: entry.request.requesterEphemeralPublicKey,
    );
    final key = _crypto.hkdfSha256(
      ikm: shared,
      salt: entry.digest,
      info: _keyInfo(
        provisioningId: provisioningId,
        requesterDeviceId: entry.request.requesterDeviceId,
        responderDeviceId: identity.deviceId,
        responderNonce: responderNonce,
      ),
      length: _keyLength,
    );
    final aad = TrustSignedCodec.encode(
      TrustProvisioningResponsePayload.aadMapFor(
        provisioningId: provisioningId,
        responderDeviceId: identity.deviceId,
        responderName: identity.name,
        requestDigest: entry.digest,
        status: ProvisioningStatus.accepted,
        providedKinds: provided,
        missingKinds: missing,
        responderNonce: responderNonce,
        responderEphemeralPublicKey: ephemeral.publicKey,
      ),
    );

    final aeadNonce = _crypto.randomBytes(_aeadNonceLength);
    final sealed = await _crypto.encryptAesGcm(
      key: key,
      nonce: aeadNonce,
      plaintext: utf8.encode(jsonEncode(data.toMap())),
      aad: aad,
    );

    final unsignedResponse = TrustProvisioningResponsePayload(
      provisioningId: provisioningId,
      responderDeviceId: identity.deviceId,
      responderName: identity.name,
      requestDigest: entry.digest,
      status: ProvisioningStatus.accepted,
      providedKinds: provided,
      missingKinds: missing,
      responderNonce: responderNonce,
      responderEphemeralPublicKey: ephemeral.publicKey,
      ciphertext: sealed.ciphertext,
      ciphertextNonce: aeadNonce,
      ciphertextMac: sealed.mac,
    );

    final signedResponse = await _sign(
      TrustSignedCodec.signingBytes(
        TrustOperationDomain.provisioningResponse,
        unsignedResponse.toUnsignedMap(),
      ),
    );
    if (signedResponse is Failure<List<int>>) {
      return Failure(signedResponse.error);
    }
    final response = unsignedResponse.copyWith(
      signature: (signedResponse as Success<List<int>>).value,
    );

    entry.response = response;
    _events.publish(
      kind: TrustEventKind.provisioningPrepared,
      deviceId: entry.request.requesterDeviceId,
      deviceName: entry.deviceName,
      transport: entry.transport,
      message: preparedMessage,
    );
    _logger.info(
      'trust_provisioning.prepared',
      preparedMessage,
      data: <String, Object?>{
        'deviceId': entry.request.requesterDeviceId,
        'provisioningId': provisioningId,
        'kinds': _wireNames(provided),
        'missing': _wireNames(missing),
        'transport': entry.transport.wireName,
      },
    );

    return Success(_responseView(response));
  }

  @override
  Future<Result<ProvisioningResponseView>> rejectRequest(
    String provisioningId,
  ) async {
    _purgeInbound();

    final entry = _inbound[provisioningId];
    if (entry == null) {
      return _failure(TrustProvisioningErrorCodes.notFound, notFound: true);
    }
    if (!entry.expiresAt.isAfter(_now())) {
      _inbound.remove(provisioningId);
      return _failure(TrustProvisioningErrorCodes.expired);
    }
    final existing = entry.response;
    if (existing != null) {
      return Success(_responseView(existing));
    }

    final local = await _localIdentity();
    if (local is Failure<PublicIdentity>) return Failure(local.error);
    final identity = (local as Success<PublicIdentity>).value;

    final unsignedResponse = TrustProvisioningResponsePayload(
      provisioningId: provisioningId,
      responderDeviceId: identity.deviceId,
      responderName: identity.name,
      requestDigest: entry.digest,
      status: ProvisioningStatus.rejected,
      providedKinds: const <ProvisioningKind>[],
      missingKinds: entry.request.kinds,
      responderNonce: _crypto.randomBytes(_nonceLength),
    );

    final signedResponse = await _sign(
      TrustSignedCodec.signingBytes(
        TrustOperationDomain.provisioningResponse,
        unsignedResponse.toUnsignedMap(),
      ),
    );
    if (signedResponse is Failure<List<int>>) {
      return Failure(signedResponse.error);
    }
    final response = unsignedResponse.copyWith(
      signature: (signedResponse as Success<List<int>>).value,
    );

    entry.response = response;
    _events.publish(
      kind: TrustEventKind.provisioningRejected,
      deviceId: entry.request.requesterDeviceId,
      deviceName: entry.deviceName,
      transport: entry.transport,
      message: rejectedMessage,
    );
    _logger.info(
      'trust_provisioning.rejected',
      rejectedMessage,
      data: <String, Object?>{
        'deviceId': entry.request.requesterDeviceId,
        'provisioningId': provisioningId,
        'transport': entry.transport.wireName,
      },
    );

    return Success(_responseView(response));
  }

  @override
  Future<Result<ProvisioningStatusView>> provisioningStatus(
    String provisioningId,
  ) async {
    final outbound = _outbound[provisioningId];
    if (outbound == null) {
      return _failure(TrustProvisioningErrorCodes.notFound, notFound: true);
    }

    final ready = outbound.readyView;
    if (ready != null) {
      final readyAt = outbound.readyAt;
      if (readyAt != null && !readyAt.add(pendingTtl).isAfter(_now())) {
        _outbound.remove(provisioningId);
        return Success(
          ProvisioningStatusView(
            state: ProvisioningState.expired,
            missingKinds: outbound.kinds,
            expiresAt: outbound.expiresAt,
          ),
        );
      }
      return Success(ready);
    }

    if (!outbound.expiresAt.isAfter(_now())) {
      // El pedido venció sin respuesta: se libera la clave efímera.
      _outbound.remove(provisioningId);
      return Success(
        ProvisioningStatusView(
          state: ProvisioningState.expired,
          missingKinds: outbound.kinds,
          expiresAt: outbound.expiresAt,
        ),
      );
    }

    final fetched = await _peerClient.fetchStatus(
      endpoint: outbound.endpoint,
      provisioningId: provisioningId,
    );
    if (fetched is Failure<ProvisioningPeerStatus>) {
      return Failure(fetched.error);
    }
    final status = (fetched as Success<ProvisioningPeerStatus>).value;
    if (status.pending) {
      return Success(
        ProvisioningStatusView(
          state: ProvisioningState.pending,
          missingKinds: outbound.kinds,
          expiresAt: outbound.expiresAt,
        ),
      );
    }

    final response = status.response;
    if (response == null) {
      return _failure(TrustProvisioningErrorCodes.invalid);
    }

    final invalid = await _validateResponse(outbound, response);
    if (invalid != null) return Failure(invalid);

    if (response.status == ProvisioningStatus.rejected) {
      _outbound.remove(provisioningId);
      _events.publish(
        kind: TrustEventKind.provisioningRejected,
        deviceId: outbound.deviceId,
        deviceName: outbound.deviceName,
        transport: outbound.endpoint.transport,
        message: rejectedMessage,
      );
      return Success(
        ProvisioningStatusView(
          state: ProvisioningState.rejected,
          missingKinds: response.missingKinds,
          expiresAt: outbound.expiresAt,
        ),
      );
    }

    final data = await _decryptResponse(outbound, response);
    if (data is Failure<TrustProvisioningData>) return Failure(data.error);
    final provisioningData = (data as Success<TrustProvisioningData>).value;

    final view = ProvisioningStatusView(
      state: ProvisioningState.ready,
      data: provisioningData,
      providedKinds: response.providedKinds,
      missingKinds: response.missingKinds,
      expiresAt: outbound.expiresAt,
    );
    // Se conserva hasta que la aplicación local confirme con [acknowledge]:
    // si falla la conexión WiFi, el operador puede reintentar sin pedir todo
    // de nuevo.
    outbound
      ..readyView = view
      ..readyAt = _now();
    _logger.info(
      'trust_provisioning.status_ready',
      'Aprovisionamiento listo',
      data: <String, Object?>{
        'deviceId': outbound.deviceId,
        'provisioningId': provisioningId,
        'kinds': _wireNames(response.providedKinds),
        'transport': outbound.endpoint.transport.wireName,
      },
    );

    return Success(view);
  }

  @override
  Future<Result<void>> acknowledge(String provisioningId) async {
    _outbound.remove(provisioningId);
    return const Success<void>(null);
  }

  @override
  Future<Result<TrustProvisioningResponsePayload?>> responseFor(
    String provisioningId,
  ) async {
    _purgeInbound();
    return Success(_inbound[provisioningId]?.response);
  }

  /// Valida firma, ids y digest de una respuesta del peer.
  Future<AppError?> _validateResponse(
    _OutboundProvisioning outbound,
    TrustProvisioningResponsePayload response,
  ) async {
    final verified = await _verify(
      publicKey: outbound.devicePublicKey,
      message: TrustSignedCodec.signingBytes(
        TrustOperationDomain.provisioningResponse,
        response.toUnsignedMap(),
      ),
      signature: response.signature,
    );
    if (verified is Failure<bool>) return verified.error;
    if (!(verified as Success<bool>).value) {
      return const InvalidOperation(
        TrustProvisioningErrorCodes.signatureInvalid,
      );
    }

    if (response.provisioningId != outbound.request.provisioningId ||
        response.responderDeviceId != outbound.deviceId ||
        !_bytesEqual(response.requestDigest, outbound.digest)) {
      return const InvalidOperation(TrustProvisioningErrorCodes.invalid);
    }

    if (response.status == ProvisioningStatus.accepted) {
      if (response.responderEphemeralPublicKey?.length != _publicKeyLength ||
          response.ciphertext == null ||
          response.ciphertext!.isEmpty ||
          response.ciphertextNonce?.length != _aeadNonceLength ||
          response.ciphertextMac == null ||
          response.ciphertextMac!.isEmpty) {
        return const InvalidOperation(TrustProvisioningErrorCodes.invalid);
      }
    }
    return null;
  }

  /// Deriva la clave con el efímero saliente y descifra el sobre aceptado.
  Future<Result<TrustProvisioningData>> _decryptResponse(
    _OutboundProvisioning outbound,
    TrustProvisioningResponsePayload response,
  ) async {
    final responderPublicKey = response.responderEphemeralPublicKey;
    final ciphertext = response.ciphertext;
    final ciphertextNonce = response.ciphertextNonce;
    final ciphertextMac = response.ciphertextMac;
    if (responderPublicKey == null ||
        ciphertext == null ||
        ciphertextNonce == null ||
        ciphertextMac == null) {
      return _failure(TrustProvisioningErrorCodes.invalid);
    }

    final shared = await _crypto.x25519SharedSecret(
      privateKey: outbound.privateKey,
      peerPublicKey: responderPublicKey,
    );
    final key = _crypto.hkdfSha256(
      ikm: shared,
      salt: outbound.digest,
      info: _keyInfo(
        provisioningId: outbound.request.provisioningId,
        requesterDeviceId: outbound.request.requesterDeviceId,
        responderDeviceId: response.responderDeviceId,
        responderNonce: response.responderNonce,
      ),
      length: _keyLength,
    );

    final clear = await _crypto.decryptAesGcm(
      key: key,
      nonce: ciphertextNonce,
      ciphertext: ciphertext,
      mac: ciphertextMac,
      aad: TrustSignedCodec.encode(response.aadMap()),
    );
    if (clear == null) {
      return _failure(TrustProvisioningErrorCodes.decryptFailed);
    }

    final parsed = _parseData(clear);
    if (parsed == null) {
      return _failure(TrustProvisioningErrorCodes.invalid);
    }
    return Success(parsed);
  }

  TrustProvisioningData? _parseData(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      return TrustProvisioningData.fromMap(decoded);
    } on FormatException {
      return null;
    }
  }

  /// Elige el endpoint para [transport] o, si es `null`, prefiere el último
  /// transporte usado y luego los directos.
  TrustedEndpoint? _selectEndpoint(
    TrustedDevice device,
    PairingTransport? transport,
  ) {
    final order = <PairingTransport>[];
    if (transport != null) {
      order.add(transport);
    } else {
      final last = device.lastTransport;
      if (last != null) order.add(last);
      for (final candidate in PairingTransport.values) {
        if (candidate != last) order.add(candidate);
      }
    }

    for (final candidate in order) {
      final direct = _directEndpoint(device, candidate);
      if (direct != null) return direct;
      final saved = <TrustedEndpoint>[
        for (final endpoint in device.endpoints)
          if (endpoint.transport == candidate && _isUsable(endpoint)) endpoint,
      ]..sort(_compareEndpoints);
      if (saved.isNotEmpty) return saved.first;
    }
    return null;
  }

  /// Endpoint directo de pareo para [transport], si `address`/`port` lo
  /// permiten y el dispositivo se vinculó o se contactó por ese transporte.
  TrustedEndpoint? _directEndpoint(
    TrustedDevice device,
    PairingTransport transport,
  ) {
    final address = device.address?.trim();
    if (address == null || address.isEmpty) return null;

    // El `address`/`port` directo pertenece al transporte con el que se
    // vinculó el equipo. `lastTransport` puede cambiar al hacer ping o al
    // aplicar un aprovisionamiento BT y no convierte una IP HTTP en una MAC.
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

  /// `lastOkAt` más reciente, luego `priority`, después host/puerto.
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

  static bool _isUsable(TrustedEndpoint endpoint) =>
      endpoint.transport != PairingTransport.http || endpoint.port != null;

  /// Elimina entrantes con `receivedAt + pendingTtl` vencido y, si
  /// [dropExpiredRequests], también los pendientes cuyo pedido ya venció.
  void _purgeInbound({bool dropExpiredRequests = false}) {
    final now = _now();
    _inbound.removeWhere((_, entry) {
      if (now.isAfter(entry.receivedAt.add(pendingTtl))) return true;
      if (dropExpiredRequests &&
          entry.response == null &&
          !entry.expiresAt.isAfter(now)) {
        return true;
      }
      return false;
    });
  }

  /// Elimina salientes vencidos para no retener claves efímeras.
  void _purgeOutbound() {
    final now = _now();
    _outbound.removeWhere((_, entry) {
      final readyAt = entry.readyAt;
      if (readyAt != null) {
        return !readyAt.add(pendingTtl).isAfter(now);
      }
      return !entry.expiresAt.isAfter(now);
    });
  }

  /// Valida que [kinds] no tenga duplicados; conserva el orden pedido.
  static List<ProvisioningKind>? _normalizeKinds(List<ProvisioningKind> kinds) {
    final seen = <ProvisioningKind>{};
    final normalized = <ProvisioningKind>[];
    for (final kind in kinds) {
      if (!seen.add(kind)) return null;
      normalized.add(kind);
    }
    return List<ProvisioningKind>.unmodifiable(normalized);
  }

  /// Intersección de servicios pedidos y entregados, o `null` si los datos
  /// incluyen un servicio no pedido.
  static List<ProvisioningKind>? _providedKinds(
    List<ProvisioningKind> requested,
    List<ProvisioningKind> delivered,
  ) {
    final requestedSet = requested.toSet();
    final provided = <ProvisioningKind>[];
    final seen = <ProvisioningKind>{};
    for (final kind in delivered) {
      if (!requestedSet.contains(kind)) return null;
      if (seen.add(kind)) provided.add(kind);
    }
    return List<ProvisioningKind>.unmodifiable(provided);
  }

  List<int> _keyInfo({
    required String provisioningId,
    required String requesterDeviceId,
    required String responderDeviceId,
    required List<int> responderNonce,
  }) => utf8.encode(
    '$keyInfoPrefix|$provisioningId|$requesterDeviceId|$responderDeviceId|'
    '${base64Encode(responderNonce)}',
  );

  Future<Result<PublicIdentity>> _localIdentity() async {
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
      VerifyIdentitySuccess(:final valid) => Success(valid),
      VerifyIdentityFailed(:final error) => Failure(error),
    };
  }

  /// SHA-256 crudo de [bytes]; el engine solo expone el hex.
  List<int> _sha256(List<int> bytes) {
    final hex = _crypto.sha256Hex(bytes);
    final digest = List<int>.filled(hex.length ~/ 2, 0, growable: false);
    for (var index = 0; index < digest.length; index++) {
      digest[index] = int.parse(
        hex.substring(index * 2, index * 2 + 2),
        radix: 16,
      );
    }
    return digest;
  }

  static bool _bytesEqual(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  static List<String> _wireNames(List<ProvisioningKind> kinds) => <String>[
    for (final kind in kinds) kind.wireName,
  ];

  static ProvisioningResponseView _responseView(
    TrustProvisioningResponsePayload response,
  ) => ProvisioningResponseView(
    provisioningId: response.provisioningId,
    status: response.status,
    providedKinds: response.providedKinds,
    missingKinds: response.missingKinds,
  );

  static Failure<T> _failure<T>(String code, {bool notFound = false}) =>
      Failure<T>(notFound ? NotFound(code) : InvalidOperation(code));
}

final class _OutboundProvisioning {
  _OutboundProvisioning({
    required this.request,
    required this.digest,
    required this.privateKey,
    required this.endpoint,
    required this.deviceId,
    required this.deviceName,
    required this.devicePublicKey,
    required this.kinds,
    required this.expiresAt,
  });

  final TrustProvisioningRequestPayload request;
  final List<int> digest;
  final List<int> privateKey;
  final TrustedEndpoint endpoint;
  final String deviceId;
  final String deviceName;
  final List<int> devicePublicKey;
  final List<ProvisioningKind> kinds;
  final DateTime expiresAt;

  /// Vista ya descifrada; se conserva hasta `acknowledge`.
  ProvisioningStatusView? readyView;

  /// Momento en que se descifró la respuesta, para la purga.
  DateTime? readyAt;
}

final class _InboundProvisioning {
  _InboundProvisioning({
    required this.request,
    required this.digest,
    required this.device,
    required this.transport,
    required this.receivedAt,
    required this.expiresAt,
  });

  final TrustProvisioningRequestPayload request;
  final List<int> digest;
  final TrustedDevice device;
  final PairingTransport transport;
  final DateTime receivedAt;
  final DateTime expiresAt;

  /// Respuesta firmada una vez que el operador aprobó o rechazó el pedido.
  TrustProvisioningResponsePayload? response;

  String get deviceName {
    final name = request.requesterName.trim();
    return name.isEmpty ? device.label : name;
  }

  ProvisioningPendingView get pendingView => ProvisioningPendingView(
    provisioningId: request.provisioningId,
    deviceId: request.requesterDeviceId,
    deviceName: deviceName,
    kinds: request.kinds,
    receivedAt: receivedAt,
    expiresAt: expiresAt,
    transport: transport,
  );
}
