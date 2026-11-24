// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:collection';
import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';

/// JSON canónico de los sobres del pareo.
///
/// [encodeRequest] y [encodeAccept] producen bytes deterministas: claves
/// ordenadas con `SplayTreeMap`, sin espacios y con base64 para bytes. Los
/// métodos `*SigningBytes` devuelven `utf8(domain) + 0x0A + JSON sin firma`,
/// que es exactamente lo que se firma con Ed25519.
///
/// El sobre de confirmación no incluye el transcript: su firma cubre el
/// transcript completo con `PairingSigningBytes` y dominio `confirm`; acá solo
/// se serializa el envoltorio.
abstract final class PairingPayloadCodec {
  /// Código estable de error para cualquier sobre malformado.
  static const String invalidCode = 'pairing_payload_invalid';

  static const int _keyLength = 32;
  static const int _nonceLength = 32;
  static const int _signatureLength = 64;
  static const int _separator = 0x0A;

  static final RegExp _sasPattern = RegExp(r'^\d{6}$');
  static final RegExp _digestPattern = RegExp(r'^[0-9a-f]{64}$');

  /// Serializa el request a bytes wire (incluye la firma si está presente).
  static List<int> encodeRequest(PairingRequestPayload payload) =>
      _encode(_requestMap(payload, includeSignature: true));

  /// Mensaje firmado del request: dominio `request` + JSON sin firma.
  static List<int> requestSigningBytes(PairingRequestPayload payload) =>
      _signingBytes(
        PairingDomain.request,
        _requestMap(payload, includeSignature: false),
      );

  /// Serializa la aceptación a bytes wire (incluye la firma si está presente).
  static List<int> encodeAccept(PairingAcceptPayload payload) =>
      _encode(_acceptMap(payload, includeSignature: true));

  /// Mensaje firmado de la aceptación: dominio `accept` + JSON sin firma.
  static List<int> acceptSigningBytes(PairingAcceptPayload payload) =>
      _signingBytes(
        PairingDomain.accept,
        _acceptMap(payload, includeSignature: false),
      );

  /// Serializa la confirmación a bytes wire.
  static List<int> encodeConfirm(PairingConfirmPayload payload) => _encode(
    SplayTreeMap<String, Object?>.from(<String, Object?>{
      'schema_version': payload.schemaVersion,
      'pairing_id': payload.pairingId,
      'role': payload.role.wireName,
      'signature': base64Encode(payload.signature),
    }),
  );

  /// Decodifica y valida un request.
  static Result<PairingRequestPayload> decodeRequest(List<int> bytes) {
    final parsed = _parse(bytes);
    if (parsed == null) return _invalid();
    if (!_isSchema(parsed, PairingRequestPayload.currentSchemaVersion)) {
      return _invalid();
    }

    final pairingId = _readNonEmpty(parsed, 'pairing_id');
    if (pairingId == null) return _invalid();

    final transport = _readTransport(parsed);
    if (transport == null) return _invalid();

    final initiatorDeviceId = _readNonEmpty(parsed, 'initiator_device_id');
    final initiatorName = _readNonEmpty(parsed, 'initiator_name');
    if (initiatorDeviceId == null || initiatorName == null) {
      return _invalid();
    }

    final initiatorPublicKey = _readFixedBytes(
      parsed,
      'initiator_public_key',
      _keyLength,
    );
    final initiatorNonce = _readFixedBytes(
      parsed,
      'initiator_nonce',
      _nonceLength,
    );
    if (initiatorPublicKey == null || initiatorNonce == null) {
      return _invalid();
    }

    final initiatorEndpoints = _readEndpoints(parsed, 'initiator_endpoints');
    if (initiatorEndpoints == null) return _invalid();

    final signatureResult = _readOptionalSignature(parsed);
    if (signatureResult.isFailure) return _invalid();

    final rawInitiatorRole = parsed['initiator_role'];
    TrustedDeviceRole? initiatorRole;
    if (rawInitiatorRole != null) {
      if (rawInitiatorRole is! String) return _invalid();
      initiatorRole = TrustedDeviceRole.tryParse(rawInitiatorRole.trim());
      if (initiatorRole == null) return _invalid();
    }

    return Success(
      PairingRequestPayload(
        schemaVersion: PairingRequestPayload.currentSchemaVersion,
        pairingId: pairingId,
        transport: transport,
        initiatorDeviceId: initiatorDeviceId,
        initiatorName: initiatorName,
        initiatorPublicKey: initiatorPublicKey,
        initiatorNonce: initiatorNonce,
        initiatorEndpoints: initiatorEndpoints,
        signature: signatureResult.valueOrNull,
        initiatorRole: initiatorRole,
      ),
    );
  }

  /// Decodifica y valida una aceptación.
  static Result<PairingAcceptPayload> decodeAccept(List<int> bytes) {
    final parsed = _parse(bytes);
    if (parsed == null) return _invalid();
    if (!_isSchema(parsed, PairingAcceptPayload.currentSchemaVersion)) {
      return _invalid();
    }

    final pairingId = _readNonEmpty(parsed, 'pairing_id');
    if (pairingId == null) return _invalid();

    final transport = _readTransport(parsed);
    if (transport == null) return _invalid();

    final responderDeviceId = _readNonEmpty(parsed, 'responder_device_id');
    final responderName = _readNonEmpty(parsed, 'responder_name');
    if (responderDeviceId == null || responderName == null) {
      return _invalid();
    }

    final responderPublicKey = _readFixedBytes(
      parsed,
      'responder_public_key',
      _keyLength,
    );
    final responderNonce = _readFixedBytes(
      parsed,
      'responder_nonce',
      _nonceLength,
    );
    if (responderPublicKey == null || responderNonce == null) {
      return _invalid();
    }

    final responderEndpoints = _readEndpoints(parsed, 'responder_endpoints');
    if (responderEndpoints == null) return _invalid();

    final requestDigest = _readNonEmpty(parsed, 'request_digest');
    if (requestDigest == null || !_digestPattern.hasMatch(requestDigest)) {
      return _invalid();
    }

    final sas = _readNonEmpty(parsed, 'sas');
    if (sas == null || !_sasPattern.hasMatch(sas)) return _invalid();

    final signatureResult = _readOptionalSignature(parsed);
    if (signatureResult.isFailure) return _invalid();

    return Success(
      PairingAcceptPayload(
        schemaVersion: PairingAcceptPayload.currentSchemaVersion,
        pairingId: pairingId,
        transport: transport,
        responderDeviceId: responderDeviceId,
        responderName: responderName,
        responderPublicKey: responderPublicKey,
        responderNonce: responderNonce,
        responderEndpoints: responderEndpoints,
        requestDigest: requestDigest,
        sas: sas,
        signature: signatureResult.valueOrNull,
      ),
    );
  }

  /// Decodifica y valida una confirmación.
  static Result<PairingConfirmPayload> decodeConfirm(List<int> bytes) {
    final parsed = _parse(bytes);
    if (parsed == null) return _invalid();
    if (!_isSchema(parsed, PairingConfirmPayload.currentSchemaVersion)) {
      return _invalid();
    }

    final pairingId = _readNonEmpty(parsed, 'pairing_id');
    if (pairingId == null) return _invalid();

    final roleName = _readNonEmpty(parsed, 'role');
    final role = roleName == null ? null : PairingRole.tryParse(roleName);
    if (role == null) return _invalid();

    final signature = _readFixedBytes(parsed, 'signature', _signatureLength);
    if (signature == null) return _invalid();

    return Success(
      PairingConfirmPayload(
        schemaVersion: PairingConfirmPayload.currentSchemaVersion,
        pairingId: pairingId,
        role: role,
        signature: signature,
      ),
    );
  }

  static List<int> _encode(SplayTreeMap<String, Object?> map) =>
      utf8.encode(jsonEncode(map));

  static List<int> _signingBytes(
    PairingDomain domain,
    SplayTreeMap<String, Object?> map,
  ) => <int>[
    ...utf8.encode(domain.wireName),
    _separator,
    ...utf8.encode(jsonEncode(map)),
  ];

  static SplayTreeMap<String, Object?> _requestMap(
    PairingRequestPayload payload, {
    required bool includeSignature,
  }) {
    final map = SplayTreeMap<String, Object?>.from(<String, Object?>{
      'schema_version': payload.schemaVersion,
      'pairing_id': payload.pairingId,
      'transport': payload.transport.wireName,
      'initiator_device_id': payload.initiatorDeviceId,
      'initiator_name': payload.initiatorName,
      'initiator_public_key': base64Encode(payload.initiatorPublicKey),
      'initiator_nonce': base64Encode(payload.initiatorNonce),
      'initiator_endpoints': payload.initiatorEndpoints
          .map((endpoint) => endpoint.toMap())
          .toList(growable: false),
    });
    final initiatorRole = payload.initiatorRole;
    // Un request viejo (rol desconocido) debe firmar/verificar exactamente
    // igual que antes: la clave solo existe si el rol está declarado.
    if (initiatorRole != null) {
      map['initiator_role'] = initiatorRole.wireName;
    }
    final signature = payload.signature;
    if (includeSignature && signature != null) {
      map['signature'] = base64Encode(signature);
    }
    return map;
  }

  static SplayTreeMap<String, Object?> _acceptMap(
    PairingAcceptPayload payload, {
    required bool includeSignature,
  }) {
    final map = SplayTreeMap<String, Object?>.from(<String, Object?>{
      'schema_version': payload.schemaVersion,
      'pairing_id': payload.pairingId,
      'transport': payload.transport.wireName,
      'responder_device_id': payload.responderDeviceId,
      'responder_name': payload.responderName,
      'responder_public_key': base64Encode(payload.responderPublicKey),
      'responder_nonce': base64Encode(payload.responderNonce),
      'responder_endpoints': payload.responderEndpoints
          .map((endpoint) => endpoint.toMap())
          .toList(growable: false),
      'request_digest': payload.requestDigest,
      'sas': payload.sas,
    });
    final signature = payload.signature;
    if (includeSignature && signature != null) {
      map['signature'] = base64Encode(signature);
    }
    return map;
  }

  static Result<T> _invalid<T>() =>
      Failure<T>(const InvalidOperation(invalidCode));

  static Map<String, dynamic>? _parse(List<int> bytes) {
    final String source;
    try {
      source = utf8.decode(bytes);
    } on FormatException {
      return null;
    }

    final Object? parsed;
    try {
      parsed = jsonDecode(source);
    } on FormatException {
      return null;
    }
    return parsed is Map<String, dynamic> ? parsed : null;
  }

  static bool _isSchema(Map<String, dynamic> json, int expected) {
    final value = json['schema_version'];
    return value is int && value == expected;
  }

  static PairingTransport? _readTransport(Map<String, dynamic> json) {
    final value = _readNonEmpty(json, 'transport');
    return value == null ? null : PairingTransport.tryParse(value);
  }

  static String? _readNonEmpty(Map<String, dynamic> json, String key) {
    final value = json[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  static List<int>? _readFixedBytes(
    Map<String, dynamic> json,
    String key,
    int length,
  ) {
    final value = _readNonEmpty(json, key);
    if (value == null) return null;
    try {
      final bytes = base64Decode(value);
      return bytes.length == length ? bytes : null;
    } on FormatException {
      return null;
    }
  }

  static Result<List<int>?> _readOptionalSignature(Map<String, dynamic> json) {
    final value = json['signature'];
    if (value == null) return const Success<List<int>?>(null);
    if (value is! String || value.isEmpty) return _invalid();
    try {
      final bytes = base64Decode(value);
      if (bytes.length != _signatureLength) return _invalid();
      return Success<List<int>?>(bytes);
    } on FormatException {
      return _invalid();
    }
  }

  static List<TrustedEndpoint>? _readEndpoints(
    Map<String, dynamic> json,
    String key,
  ) {
    final value = json[key];
    if (value is! List) return null;

    final endpoints = <TrustedEndpoint>[];
    for (final item in value) {
      if (item is! Map) return null;
      final parsed = TrustedEndpoint.fromMap(Map<String, Object?>.from(item));
      final endpoint = parsed.valueOrNull;
      if (endpoint == null) return null;
      endpoints.add(endpoint);
    }
    return endpoints;
  }
}
