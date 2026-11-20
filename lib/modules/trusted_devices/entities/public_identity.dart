// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Parte pública de la identidad local: sin clave privada.
///
/// Es lo que pueden consumir la UI, SDUI, el catálogo o cualquier otro
/// transporte sin riesgo de filtrar la semilla.
final class PublicIdentity extends Equatable {
  PublicIdentity({
    required this.deviceId,
    required List<int> publicKey,
    required this.keyId,
    required this.createdAt,
    required this.name,
    required this.schemaVersion,
    required this.algorithm,
  }) : publicKey = List<int>.unmodifiable(publicKey);

  final String deviceId;
  final List<int> publicKey;
  final String keyId;
  final DateTime createdAt;
  final String name;
  final int schemaVersion;
  final String algorithm;

  /// Huella pública: SHA-256 hex lowercase de [publicKey].
  String get fingerprint => keyId;

  static const int _publicKeyLength = 32;
  static const int _fingerprintLength = 64;
  static final RegExp _hexPattern = RegExp(r'^[0-9a-fA-F]+$');

  /// Serializa la identidad pública (sin clave privada) a un mapa JSON-like.
  ///
  /// [fingerprint] se escribe igual a [keyId] porque es su alias público.
  Map<String, dynamic> toMap() => {
    'device_id': deviceId,
    'public_key': base64Encode(publicKey),
    'key_id': keyId,
    'fingerprint': fingerprint,
    'created_at': createdAt.toUtc().toIso8601String(),
    'name': name,
    'schema_version': schemaVersion,
    'algorithm': algorithm,
  };

  /// Parsea y valida una identidad pública serializada.
  ///
  /// Devuelve `null` ante cualquier dato inconsistente, sin lanzar: IDs o
  /// textos vacíos, clave pública que no sea base64 de 32 bytes, `key_id` o
  /// `fingerprint` que no sean 64 hex, huella distinta de `key_id`, fecha
  /// inválida o `schema_version` no positivo.
  static PublicIdentity? fromMap(Map<String, dynamic> map) {
    final deviceId = _readNonEmpty(map['device_id']);
    if (deviceId == null) return null;

    final publicKey = _readPublicKey(map['public_key']);
    if (publicKey == null) return null;

    final keyId = _readFingerprint(map['key_id']);
    if (keyId == null) return null;
    final fingerprint = _readFingerprint(map['fingerprint']);
    if (fingerprint == null || fingerprint != keyId) return null;

    final createdAt = _readDate(map['created_at']);
    if (createdAt == null) return null;

    final name = _readNonEmpty(map['name']);
    if (name == null) return null;

    final schemaVersion = map['schema_version'];
    if (schemaVersion is! int || schemaVersion < 1) return null;

    final algorithm = _readNonEmpty(map['algorithm']);
    if (algorithm == null) return null;

    return PublicIdentity(
      deviceId: deviceId,
      publicKey: publicKey,
      keyId: keyId,
      createdAt: createdAt,
      name: name,
      schemaVersion: schemaVersion,
      algorithm: algorithm,
    );
  }

  static String? _readNonEmpty(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  static DateTime? _readDate(Object? raw) {
    if (raw is! String) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  static List<int>? _readPublicKey(Object? raw) {
    if (raw is! String) return null;
    try {
      final bytes = base64Decode(raw);
      return bytes.length == _publicKeyLength ? bytes : null;
    } on FormatException {
      return null;
    }
  }

  static String? _readFingerprint(Object? raw) {
    final value = _readNonEmpty(raw);
    if (value == null ||
        value.length != _fingerprintLength ||
        !_hexPattern.hasMatch(value)) {
      return null;
    }
    return value.toLowerCase();
  }

  @override
  List<Object?> get props => [
    deviceId,
    keyId,
    createdAt,
    name,
    schemaVersion,
    algorithm,
  ];

  @override
  String toString() =>
      'PublicIdentity(deviceId: $deviceId, keyId: $keyId, name: $name)';
}
