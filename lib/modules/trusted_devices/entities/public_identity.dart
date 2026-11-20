// SPDX-License-Identifier: AGPL-3.0-or-later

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
