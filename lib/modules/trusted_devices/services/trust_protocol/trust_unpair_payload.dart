// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:equatable/equatable.dart';

const int _nonceLength = 32;
const int _signatureLength = 64;

/// Sobre con el que un equipo deja de confiar en otro.
///
/// La [signature] cubre [toUnsignedMap] con el dominio `unpair`; el codec no la
/// calcula ni la verifica.
final class TrustUnpairPayload extends Equatable {
  TrustUnpairPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.unpairId,
    required this.senderDeviceId,
    required this.senderName,
    required this.targetDeviceId,
    required List<int> senderNonce,
    List<int>? signature,
  }) : senderNonce = List<int>.unmodifiable(senderNonce),
       signature = signature == null ? null : List<int>.unmodifiable(signature);

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String unpairId;
  final String senderDeviceId;

  /// Nombre visible del emisor; puede ser vacío.
  final String senderName;

  /// Equipo que se deja de confiar.
  final String targetDeviceId;

  /// Nonce de 32 bytes generado por el emisor.
  final List<int> senderNonce;

  /// Firma Ed25519 de 64 bytes o `null` si el sobre aún no se firmó.
  final List<int>? signature;

  /// Campos snake_case que entran en la firma (sin `signature`).
  Map<String, dynamic> toUnsignedMap() => <String, dynamic>{
    'schema_version': schemaVersion,
    'unpair_id': unpairId,
    'sender_device_id': senderDeviceId,
    'sender_name': senderName,
    'target_device_id': targetDeviceId,
    'sender_nonce': base64Encode(senderNonce),
  };

  /// Sobre wire completo; incluye `signature` en base64 solo si existe.
  Map<String, dynamic> toMap() {
    final map = toUnsignedMap();
    final signature = this.signature;
    if (signature != null) map['signature'] = base64Encode(signature);
    return map;
  }

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  TrustUnpairPayload copyWith({List<int>? signature}) => TrustUnpairPayload(
    schemaVersion: schemaVersion,
    unpairId: unpairId,
    senderDeviceId: senderDeviceId,
    senderName: senderName,
    targetDeviceId: targetDeviceId,
    senderNonce: senderNonce,
    signature: signature ?? this.signature,
  );

  /// Parsea [json] de forma estricta: devuelve `null` ante cualquier campo
  /// faltante, tipo incorrecto o longitud inválida.
  static TrustUnpairPayload? fromMap(Map<String, dynamic> json) {
    final schema = json['schema_version'];
    if (schema is! int || schema != currentSchemaVersion) return null;

    final unpairId = _readNonEmpty(json, 'unpair_id');
    final senderDeviceId = _readNonEmpty(json, 'sender_device_id');
    final senderName = _readString(json, 'sender_name');
    final targetDeviceId = _readNonEmpty(json, 'target_device_id');
    if (unpairId == null ||
        senderDeviceId == null ||
        senderName == null ||
        targetDeviceId == null) {
      return null;
    }

    final senderNonce = _readFixedBytes(json, 'sender_nonce', _nonceLength);
    if (senderNonce == null) return null;

    final List<int>? signature;
    if (json['signature'] == null) {
      signature = null;
    } else {
      signature = _readFixedBytes(json, 'signature', _signatureLength);
      if (signature == null) return null;
    }

    return TrustUnpairPayload(
      schemaVersion: currentSchemaVersion,
      unpairId: unpairId,
      senderDeviceId: senderDeviceId,
      senderName: senderName,
      targetDeviceId: targetDeviceId,
      senderNonce: senderNonce,
      signature: signature,
    );
  }

  @override
  List<Object?> get props => [
    schemaVersion,
    unpairId,
    senderDeviceId,
    senderName,
    targetDeviceId,
    senderNonce,
    signature,
  ];

  @override
  String toString() =>
      'TrustUnpairPayload(unpairId: $unpairId, sender: $senderDeviceId, '
      'target: $targetDeviceId, signed: ${signature != null})';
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
