// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:equatable/equatable.dart';

const int _publicKeyLength = 32;
const int _nonceLength = 32;
const int _digestLength = 32;
const int _ciphertextNonceLength = 12;
const int _ciphertextMacLength = 16;
const int _signatureLength = 64;

/// Servicios que un equipo pide aprovisionar para completar el pareo.
enum ProvisioningKind {
  wifi('wifi'),
  bluetooth('bt');

  const ProvisioningKind(this.wireName);

  /// Nombre estable que viaja en el wire.
  final String wireName;

  /// Devuelve el tipo cuyo [wireName] coincide con [value], o `null`.
  static ProvisioningKind? tryParse(String value) {
    for (final kind in values) {
      if (kind.wireName == value) return kind;
    }
    return null;
  }
}

/// Resultado del respondedor a un pedido de aprovisionamiento.
enum ProvisioningStatus {
  accepted('accepted'),
  rejected('rejected');

  const ProvisioningStatus(this.wireName);

  /// Nombre estable que viaja en el wire.
  final String wireName;

  /// Devuelve el estado cuyo [wireName] coincide con [value], o `null`.
  static ProvisioningStatus? tryParse(String value) {
    for (final status in values) {
      if (status.wireName == value) return status;
    }
    return null;
  }
}

/// Pedido firmado para aprovisionar WiFi y Bluetooth y así completar el pareo.
///
/// La [signature] cubre [toUnsignedMap] con el dominio `provisioningRequest`;
/// el codec no la calcula ni la verifica. La validación temporal de
/// [expiresAt] la hace el engine usando [maxLifetime].
final class TrustProvisioningRequestPayload extends Equatable {
  TrustProvisioningRequestPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.provisioningId,
    required this.requesterDeviceId,
    required this.requesterName,
    required List<ProvisioningKind> kinds,
    required List<int> requesterEphemeralPublicKey,
    required List<int> requesterNonce,
    required DateTime expiresAt,
    List<int>? signature,
  }) : kinds = List<ProvisioningKind>.unmodifiable(kinds),
       requesterEphemeralPublicKey = List<int>.unmodifiable(
         requesterEphemeralPublicKey,
       ),
       requesterNonce = List<int>.unmodifiable(requesterNonce),
       expiresAt = expiresAt.toUtc(),
       signature = signature == null ? null : List<int>.unmodifiable(signature),
       assert(kinds.isNotEmpty, 'at least one kind is required'),
       assert(kinds.toSet().length == kinds.length, 'kinds must be unique');

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  /// Vida máxima recomendada de un pedido. El engine decide si [expiresAt]
  /// sigue vigente; este contrato solo documenta la ventana esperada.
  static const Duration maxLifetime = Duration(seconds: 120);

  final int schemaVersion;
  final String provisioningId;
  final String requesterDeviceId;

  /// Nombre visible del solicitante; puede ser vacío.
  final String requesterName;

  /// Servicios pedidos; WiFi y Bluetooth viajan juntos para completar el pareo.
  final List<ProvisioningKind> kinds;

  /// Clave pública X25519 efímera de 32 bytes del solicitante.
  final List<int> requesterEphemeralPublicKey;

  /// Nonce de 32 bytes generado por el solicitante.
  final List<int> requesterNonce;

  /// Vencimiento del pedido, normalizado a UTC; en el wire es ISO-8601 UTC.
  final DateTime expiresAt;

  /// Firma Ed25519 de 64 bytes o `null` si el sobre aún no se firmó.
  final List<int>? signature;

  /// Campos snake_case que entran en la firma (sin `signature`).
  Map<String, dynamic> toUnsignedMap() => <String, dynamic>{
    'schema_version': schemaVersion,
    'provisioning_id': provisioningId,
    'requester_device_id': requesterDeviceId,
    'requester_name': requesterName,
    'kinds': kinds.map((kind) => kind.wireName).toList(growable: false),
    'requester_ephemeral_public_key': base64Encode(requesterEphemeralPublicKey),
    'requester_nonce': base64Encode(requesterNonce),
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };

  /// Sobre wire completo; incluye `signature` en base64 solo si existe.
  Map<String, dynamic> toMap() {
    final map = toUnsignedMap();
    final signature = this.signature;
    if (signature != null) map['signature'] = base64Encode(signature);
    return map;
  }

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  TrustProvisioningRequestPayload copyWith({List<int>? signature}) =>
      TrustProvisioningRequestPayload(
        schemaVersion: schemaVersion,
        provisioningId: provisioningId,
        requesterDeviceId: requesterDeviceId,
        requesterName: requesterName,
        kinds: kinds,
        requesterEphemeralPublicKey: requesterEphemeralPublicKey,
        requesterNonce: requesterNonce,
        expiresAt: expiresAt,
        signature: signature ?? this.signature,
      );

  /// Parsea [json] de forma estricta: devuelve `null` ante cualquier campo
  /// faltante, tipo incorrecto, longitud inválida, tipo duplicado o fecha
  /// inválida.
  static TrustProvisioningRequestPayload? fromMap(Map<String, dynamic> json) {
    final schema = json['schema_version'];
    if (schema is! int || schema != currentSchemaVersion) return null;

    final provisioningId = _readNonEmpty(json, 'provisioning_id');
    final requesterDeviceId = _readNonEmpty(json, 'requester_device_id');
    final requesterName = _readString(json, 'requester_name');
    if (provisioningId == null ||
        requesterDeviceId == null ||
        requesterName == null) {
      return null;
    }

    final kinds = _readKinds(json, 'kinds');
    if (kinds == null || kinds.isEmpty) return null;

    final requesterEphemeralPublicKey = _readFixedBytes(
      json,
      'requester_ephemeral_public_key',
      _publicKeyLength,
    );
    final requesterNonce = _readFixedBytes(
      json,
      'requester_nonce',
      _nonceLength,
    );
    if (requesterEphemeralPublicKey == null || requesterNonce == null) {
      return null;
    }

    final expiresAtRaw = json['expires_at'];
    final expiresAt = expiresAtRaw is String
        ? DateTime.tryParse(expiresAtRaw)
        : null;
    if (expiresAt == null) return null;

    final List<int>? signature;
    if (json['signature'] == null) {
      signature = null;
    } else {
      signature = _readFixedBytes(json, 'signature', _signatureLength);
      if (signature == null) return null;
    }

    return TrustProvisioningRequestPayload(
      schemaVersion: currentSchemaVersion,
      provisioningId: provisioningId,
      requesterDeviceId: requesterDeviceId,
      requesterName: requesterName,
      kinds: kinds,
      requesterEphemeralPublicKey: requesterEphemeralPublicKey,
      requesterNonce: requesterNonce,
      expiresAt: expiresAt,
      signature: signature,
    );
  }

  @override
  List<Object?> get props => [
    schemaVersion,
    provisioningId,
    requesterDeviceId,
    requesterName,
    kinds,
    requesterEphemeralPublicKey,
    requesterNonce,
    expiresAt,
    signature,
  ];

  @override
  String toString() =>
      'TrustProvisioningRequestPayload(id: $provisioningId, '
      'requester: $requesterDeviceId, '
      'kinds: ${kinds.map((kind) => kind.wireName).join(',')}, '
      'signed: ${signature != null})';
}

/// Respuesta firmada al [TrustProvisioningRequestPayload].
///
/// La [signature] cubre [toUnsignedMap] con el dominio `provisioningResponse`.
/// [aadMap] es la cabecera autenticada que el engine pasa como AAD de AES-GCM
/// vía `TrustSignedCodec.encode(aadMap())`.
final class TrustProvisioningResponsePayload extends Equatable {
  TrustProvisioningResponsePayload({
    this.schemaVersion = currentSchemaVersion,
    required this.provisioningId,
    required this.responderDeviceId,
    required this.responderName,
    required List<int> requestDigest,
    required this.status,
    required List<ProvisioningKind> providedKinds,
    required List<ProvisioningKind> missingKinds,
    required List<int> responderNonce,
    List<int>? responderEphemeralPublicKey,
    List<int>? ciphertext,
    List<int>? ciphertextNonce,
    List<int>? ciphertextMac,
    List<int>? signature,
  }) : requestDigest = List<int>.unmodifiable(requestDigest),
       providedKinds = List<ProvisioningKind>.unmodifiable(providedKinds),
       missingKinds = List<ProvisioningKind>.unmodifiable(missingKinds),
       responderNonce = List<int>.unmodifiable(responderNonce),
       responderEphemeralPublicKey = responderEphemeralPublicKey == null
           ? null
           : List<int>.unmodifiable(responderEphemeralPublicKey),
       ciphertext = ciphertext == null
           ? null
           : List<int>.unmodifiable(ciphertext),
       ciphertextNonce = ciphertextNonce == null
           ? null
           : List<int>.unmodifiable(ciphertextNonce),
       ciphertextMac = ciphertextMac == null
           ? null
           : List<int>.unmodifiable(ciphertextMac),
       signature = signature == null ? null : List<int>.unmodifiable(signature),
       assert(
         status == ProvisioningStatus.accepted
             ? providedKinds.isNotEmpty
             : providedKinds.isEmpty,
         'accepted requires provided kinds; rejected forbids them',
       ),
       assert(
         !providedKinds.any(missingKinds.contains),
         'provided and missing kinds must be disjoint',
       ),
       assert(
         providedKinds.toSet().length == providedKinds.length &&
             missingKinds.toSet().length == missingKinds.length,
         'kind lists must not contain duplicates',
       ),
       assert(
         status == ProvisioningStatus.accepted
             ? responderEphemeralPublicKey != null &&
                   ciphertext != null &&
                   ciphertextNonce != null &&
                   ciphertextMac != null
             : responderEphemeralPublicKey == null &&
                   ciphertext == null &&
                   ciphertextNonce == null &&
                   ciphertextMac == null,
         'accepted requires the full envelope; rejected forbids it',
       );

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String provisioningId;
  final String responderDeviceId;

  /// Nombre visible del respondedor; puede ser vacío.
  final String responderName;

  /// SHA-256 de los bytes wire exactos del pedido; 32 bytes.
  final List<int> requestDigest;

  final ProvisioningStatus status;

  /// Servicios efectivamente aprovisionados.
  final List<ProvisioningKind> providedKinds;

  /// Servicios pedidos que no se pudieron aprovisionar.
  final List<ProvisioningKind> missingKinds;

  /// Nonce de 32 bytes del respondedor; entra en la derivación HKDF.
  final List<int> responderNonce;

  /// Clave pública X25519 efímera de 32 bytes; obligatoria si [status] es
  /// `accepted` y ausente si es `rejected`.
  final List<int>? responderEphemeralPublicKey;

  /// Sobre AES-GCM con el plaintext del engine; obligatorio si es `accepted`.
  final List<int>? ciphertext;

  /// Nonce AES-GCM de 12 bytes; obligatorio si es `accepted`.
  final List<int>? ciphertextNonce;

  /// MAC AES-GCM de 16 bytes; obligatorio si es `accepted`.
  final List<int>? ciphertextMac;

  /// Firma Ed25519 de 64 bytes o `null` si el sobre aún no se firmó.
  final List<int>? signature;

  /// Cabecera autenticada (sin sobre ni `signature`) para el AAD de AES-GCM.
  Map<String, dynamic> aadMap() => aadMapFor(
    schemaVersion: schemaVersion,
    provisioningId: provisioningId,
    responderDeviceId: responderDeviceId,
    responderName: responderName,
    requestDigest: requestDigest,
    status: status,
    providedKinds: providedKinds,
    missingKinds: missingKinds,
    responderNonce: responderNonce,
    responderEphemeralPublicKey: responderEphemeralPublicKey,
  );

  /// Construye la cabecera autenticada sin exigir el sobre completo.
  ///
  /// El respondedor necesita el AAD de AES-GCM antes de tener el ciphertext,
  /// el nonce y el MAC; por eso este constructor de mapa existe aparte de
  /// [aadMap]. Los campos coinciden exactamente con [aadMap] y con el orden
  /// canónico de `TrustSignedCodec.encode`.
  static Map<String, dynamic> aadMapFor({
    int schemaVersion = currentSchemaVersion,
    required String provisioningId,
    required String responderDeviceId,
    required String responderName,
    required List<int> requestDigest,
    required ProvisioningStatus status,
    required List<ProvisioningKind> providedKinds,
    required List<ProvisioningKind> missingKinds,
    required List<int> responderNonce,
    List<int>? responderEphemeralPublicKey,
  }) {
    final map = <String, dynamic>{
      'schema_version': schemaVersion,
      'provisioning_id': provisioningId,
      'responder_device_id': responderDeviceId,
      'responder_name': responderName,
      'request_digest': base64Encode(requestDigest),
      'status': status.wireName,
      'provided_kinds': providedKinds
          .map((kind) => kind.wireName)
          .toList(growable: false),
      'missing_kinds': missingKinds
          .map((kind) => kind.wireName)
          .toList(growable: false),
      'responder_nonce': base64Encode(responderNonce),
    };
    if (responderEphemeralPublicKey != null) {
      map['responder_ephemeral_public_key'] = base64Encode(
        responderEphemeralPublicKey,
      );
    }
    return map;
  }

  /// Campos snake_case que entran en la firma (sin `signature`).
  Map<String, dynamic> toUnsignedMap() {
    final map = aadMap();
    final ciphertext = this.ciphertext;
    if (ciphertext != null) map['ciphertext'] = base64Encode(ciphertext);
    final ciphertextNonce = this.ciphertextNonce;
    if (ciphertextNonce != null) {
      map['ciphertext_nonce'] = base64Encode(ciphertextNonce);
    }
    final ciphertextMac = this.ciphertextMac;
    if (ciphertextMac != null) {
      map['ciphertext_mac'] = base64Encode(ciphertextMac);
    }
    return map;
  }

  /// Sobre wire completo; incluye `signature` en base64 solo si existe.
  Map<String, dynamic> toMap() {
    final map = toUnsignedMap();
    final signature = this.signature;
    if (signature != null) map['signature'] = base64Encode(signature);
    return map;
  }

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  TrustProvisioningResponsePayload copyWith({List<int>? signature}) =>
      TrustProvisioningResponsePayload(
        schemaVersion: schemaVersion,
        provisioningId: provisioningId,
        responderDeviceId: responderDeviceId,
        responderName: responderName,
        requestDigest: requestDigest,
        status: status,
        providedKinds: providedKinds,
        missingKinds: missingKinds,
        responderNonce: responderNonce,
        responderEphemeralPublicKey: responderEphemeralPublicKey,
        ciphertext: ciphertext,
        ciphertextNonce: ciphertextNonce,
        ciphertextMac: ciphertextMac,
        signature: signature ?? this.signature,
      );

  /// Parsea [json] de forma estricta: devuelve `null` ante cualquier campo
  /// faltante, tipo incorrecto, longitud inválida o combinación de estado,
  /// kinds y sobre inconsistente.
  static TrustProvisioningResponsePayload? fromMap(Map<String, dynamic> json) {
    final schema = json['schema_version'];
    if (schema is! int || schema != currentSchemaVersion) return null;

    final provisioningId = _readNonEmpty(json, 'provisioning_id');
    final responderDeviceId = _readNonEmpty(json, 'responder_device_id');
    final responderName = _readString(json, 'responder_name');
    if (provisioningId == null ||
        responderDeviceId == null ||
        responderName == null) {
      return null;
    }

    final requestDigest = _readFixedBytes(
      json,
      'request_digest',
      _digestLength,
    );
    if (requestDigest == null) return null;

    final statusName = _readNonEmpty(json, 'status');
    final status = statusName == null
        ? null
        : ProvisioningStatus.tryParse(statusName);
    if (status == null) return null;

    final providedKinds = _readKinds(json, 'provided_kinds');
    final missingKinds = _readKinds(json, 'missing_kinds');
    if (providedKinds == null || missingKinds == null) return null;
    if (providedKinds.any(missingKinds.contains)) return null;

    final responderNonce = _readFixedBytes(
      json,
      'responder_nonce',
      _nonceLength,
    );
    if (responderNonce == null) return null;

    final List<int>? responderEphemeralPublicKey;
    if (json['responder_ephemeral_public_key'] == null) {
      responderEphemeralPublicKey = null;
    } else {
      responderEphemeralPublicKey = _readFixedBytes(
        json,
        'responder_ephemeral_public_key',
        _publicKeyLength,
      );
      if (responderEphemeralPublicKey == null) return null;
    }

    final List<int>? ciphertext = json['ciphertext'] == null
        ? null
        : _readBytes(json, 'ciphertext');
    final List<int>? ciphertextNonce = json['ciphertext_nonce'] == null
        ? null
        : _readFixedBytes(json, 'ciphertext_nonce', _ciphertextNonceLength);
    final List<int>? ciphertextMac = json['ciphertext_mac'] == null
        ? null
        : _readFixedBytes(json, 'ciphertext_mac', _ciphertextMacLength);

    final accepted = status == ProvisioningStatus.accepted;
    if (accepted) {
      if (providedKinds.isEmpty ||
          responderEphemeralPublicKey == null ||
          ciphertext == null ||
          ciphertextNonce == null ||
          ciphertextMac == null) {
        return null;
      }
    } else {
      if (providedKinds.isNotEmpty ||
          responderEphemeralPublicKey != null ||
          json['ciphertext'] != null ||
          json['ciphertext_nonce'] != null ||
          json['ciphertext_mac'] != null) {
        return null;
      }
    }

    final List<int>? signature;
    if (json['signature'] == null) {
      signature = null;
    } else {
      signature = _readFixedBytes(json, 'signature', _signatureLength);
      if (signature == null) return null;
    }

    return TrustProvisioningResponsePayload(
      schemaVersion: currentSchemaVersion,
      provisioningId: provisioningId,
      responderDeviceId: responderDeviceId,
      responderName: responderName,
      requestDigest: requestDigest,
      status: status,
      providedKinds: providedKinds,
      missingKinds: missingKinds,
      responderNonce: responderNonce,
      responderEphemeralPublicKey: responderEphemeralPublicKey,
      ciphertext: ciphertext,
      ciphertextNonce: ciphertextNonce,
      ciphertextMac: ciphertextMac,
      signature: signature,
    );
  }

  @override
  List<Object?> get props => [
    schemaVersion,
    provisioningId,
    responderDeviceId,
    responderName,
    requestDigest,
    status,
    providedKinds,
    missingKinds,
    responderNonce,
    responderEphemeralPublicKey,
    ciphertext,
    ciphertextNonce,
    ciphertextMac,
    signature,
  ];

  @override
  String toString() =>
      'TrustProvisioningResponsePayload(id: $provisioningId, '
      'responder: $responderDeviceId, status: ${status.wireName}, '
      'provided: ${providedKinds.map((kind) => kind.wireName).join(',')}, '
      'missing: ${missingKinds.map((kind) => kind.wireName).join(',')}, '
      'signed: ${signature != null})';
}

String? _readString(Map<String, dynamic> json, String key) {
  final value = json[key];
  return value is String ? value : null;
}

String? _readNonEmpty(Map<String, dynamic> json, String key) {
  final value = json[key];
  return value is String && value.isNotEmpty ? value : null;
}

List<int>? _readFixedBytes(Map<String, dynamic> json, String key, int length) {
  final value = _readNonEmpty(json, key);
  if (value == null) return null;
  try {
    final bytes = base64Decode(value);
    return bytes.length == length ? bytes : null;
  } on FormatException {
    return null;
  }
}

List<int>? _readBytes(Map<String, dynamic> json, String key) {
  final value = _readNonEmpty(json, key);
  if (value == null) return null;
  try {
    final bytes = base64Decode(value);
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

List<ProvisioningKind>? _readKinds(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List) return null;
  final kinds = <ProvisioningKind>[];
  final seen = <ProvisioningKind>{};
  for (final item in value) {
    if (item is! String) return null;
    final kind = ProvisioningKind.tryParse(item);
    if (kind == null || !seen.add(kind)) return null;
    kinds.add(kind);
  }
  return kinds;
}
