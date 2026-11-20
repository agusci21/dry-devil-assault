// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

const int _nonceLength = 32;
const int _signatureLength = 64;

/// Primer sobre del protocolo de confianza.
///
/// Un equipo pregunta si el otro sigue presente y confiable. La [signature]
/// cubre [toUnsignedMap] con el dominio `ping`; el codec no la calcula ni la
/// verifica.
final class TrustPingPayload extends Equatable {
  TrustPingPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.pingId,
    required this.senderDeviceId,
    required this.senderName,
    required List<int> senderNonce,
    required this.transport,
    List<int>? signature,
  }) : senderNonce = List<int>.unmodifiable(senderNonce),
       signature = signature == null ? null : List<int>.unmodifiable(signature);

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String pingId;
  final String senderDeviceId;

  /// Nombre visible del emisor; puede ser vacío.
  final String senderName;

  /// Nonce de 32 bytes generado por el emisor.
  final List<int> senderNonce;

  final PairingTransport transport;

  /// Firma Ed25519 de 64 bytes o `null` si el sobre aún no se firmó.
  final List<int>? signature;

  /// Campos snake_case que entran en la firma (sin `signature`).
  Map<String, dynamic> toUnsignedMap() => <String, dynamic>{
    'schema_version': schemaVersion,
    'ping_id': pingId,
    'sender_device_id': senderDeviceId,
    'sender_name': senderName,
    'sender_nonce': base64Encode(senderNonce),
    'transport': transport.wireName,
  };

  /// Sobre wire completo; incluye `signature` en base64 solo si existe.
  Map<String, dynamic> toMap() {
    final map = toUnsignedMap();
    final signature = this.signature;
    if (signature != null) map['signature'] = base64Encode(signature);
    return map;
  }

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  TrustPingPayload copyWith({List<int>? signature}) => TrustPingPayload(
    schemaVersion: schemaVersion,
    pingId: pingId,
    senderDeviceId: senderDeviceId,
    senderName: senderName,
    senderNonce: senderNonce,
    transport: transport,
    signature: signature ?? this.signature,
  );

  /// Parsea [json] de forma estricta: devuelve `null` ante cualquier campo
  /// faltante, tipo incorrecto, longitud inválida o transporte desconocido.
  static TrustPingPayload? fromMap(Map<String, dynamic> json) {
    final schema = json['schema_version'];
    if (schema is! int || schema != currentSchemaVersion) return null;

    final pingId = _readNonEmpty(json, 'ping_id');
    final senderDeviceId = _readNonEmpty(json, 'sender_device_id');
    final senderName = _readString(json, 'sender_name');
    if (pingId == null || senderDeviceId == null || senderName == null) {
      return null;
    }

    final senderNonce = _readFixedBytes(json, 'sender_nonce', _nonceLength);
    if (senderNonce == null) return null;

    final transportName = _readNonEmpty(json, 'transport');
    final transport = transportName == null
        ? null
        : PairingTransport.tryParse(transportName);
    if (transport == null) return null;

    final List<int>? signature;
    if (json['signature'] == null) {
      signature = null;
    } else {
      signature = _readFixedBytes(json, 'signature', _signatureLength);
      if (signature == null) return null;
    }

    return TrustPingPayload(
      schemaVersion: currentSchemaVersion,
      pingId: pingId,
      senderDeviceId: senderDeviceId,
      senderName: senderName,
      senderNonce: senderNonce,
      transport: transport,
      signature: signature,
    );
  }

  @override
  List<Object?> get props => [
    schemaVersion,
    pingId,
    senderDeviceId,
    senderName,
    senderNonce,
    transport,
    signature,
  ];

  @override
  String toString() =>
      'TrustPingPayload(pingId: $pingId, sender: $senderDeviceId, '
      'transport: ${transport.wireName}, signed: ${signature != null})';
}

/// Respuesta al [TrustPingPayload].
///
/// La [signature] cubre [toUnsignedMap] con el dominio `pong`; el codec no la
/// calcula ni la verifica.
final class TrustPongPayload extends Equatable {
  TrustPongPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.pingId,
    required this.responderDeviceId,
    required this.responderName,
    required List<int> responderNonce,
    required this.transport,
    List<int>? signature,
  }) : responderNonce = List<int>.unmodifiable(responderNonce),
       signature = signature == null ? null : List<int>.unmodifiable(signature);

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String pingId;
  final String responderDeviceId;

  /// Nombre visible del respondedor; puede ser vacío.
  final String responderName;

  /// Nonce de 32 bytes generado por el respondedor.
  final List<int> responderNonce;

  final PairingTransport transport;

  /// Firma Ed25519 de 64 bytes o `null` si el sobre aún no se firmó.
  final List<int>? signature;

  /// Campos snake_case que entran en la firma (sin `signature`).
  Map<String, dynamic> toUnsignedMap() => <String, dynamic>{
    'schema_version': schemaVersion,
    'ping_id': pingId,
    'responder_device_id': responderDeviceId,
    'responder_name': responderName,
    'responder_nonce': base64Encode(responderNonce),
    'transport': transport.wireName,
  };

  /// Sobre wire completo; incluye `signature` en base64 solo si existe.
  Map<String, dynamic> toMap() {
    final map = toUnsignedMap();
    final signature = this.signature;
    if (signature != null) map['signature'] = base64Encode(signature);
    return map;
  }

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  TrustPongPayload copyWith({List<int>? signature}) => TrustPongPayload(
    schemaVersion: schemaVersion,
    pingId: pingId,
    responderDeviceId: responderDeviceId,
    responderName: responderName,
    responderNonce: responderNonce,
    transport: transport,
    signature: signature ?? this.signature,
  );

  /// Parsea [json] de forma estricta: devuelve `null` ante cualquier campo
  /// faltante, tipo incorrecto, longitud inválida o transporte desconocido.
  static TrustPongPayload? fromMap(Map<String, dynamic> json) {
    final schema = json['schema_version'];
    if (schema is! int || schema != currentSchemaVersion) return null;

    final pingId = _readNonEmpty(json, 'ping_id');
    final responderDeviceId = _readNonEmpty(json, 'responder_device_id');
    final responderName = _readString(json, 'responder_name');
    if (pingId == null || responderDeviceId == null || responderName == null) {
      return null;
    }

    final responderNonce = _readFixedBytes(
      json,
      'responder_nonce',
      _nonceLength,
    );
    if (responderNonce == null) return null;

    final transportName = _readNonEmpty(json, 'transport');
    final transport = transportName == null
        ? null
        : PairingTransport.tryParse(transportName);
    if (transport == null) return null;

    final List<int>? signature;
    if (json['signature'] == null) {
      signature = null;
    } else {
      signature = _readFixedBytes(json, 'signature', _signatureLength);
      if (signature == null) return null;
    }

    return TrustPongPayload(
      schemaVersion: currentSchemaVersion,
      pingId: pingId,
      responderDeviceId: responderDeviceId,
      responderName: responderName,
      responderNonce: responderNonce,
      transport: transport,
      signature: signature,
    );
  }

  @override
  List<Object?> get props => [
    schemaVersion,
    pingId,
    responderDeviceId,
    responderName,
    responderNonce,
    transport,
    signature,
  ];

  @override
  String toString() =>
      'TrustPongPayload(pingId: $pingId, responder: $responderDeviceId, '
      'transport: ${transport.wireName}, signed: ${signature != null})';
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
