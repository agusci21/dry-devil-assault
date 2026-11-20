// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';

/// Identidad criptográfica local del equipo (Ed25519).
///
/// La clave privada es la semilla de 32 bytes de Ed25519. Nunca se loguea, no
/// se persiste en Hive ni se expone a la UI; [toString] la redacta y el resto
/// de la aplicación usa [publicIdentity].
final class LocalIdentity extends Equatable {
  LocalIdentity({
    required this.deviceId,
    required List<int> publicKey,
    required List<int> privateKey,
    required this.keyId,
    required this.createdAt,
    required this.name,
    this.schemaVersion = currentSchemaVersion,
    this.algorithm = ed25519Algorithm,
  }) : publicKey = List<int>.unmodifiable(publicKey),
       privateKey = List<int>.unmodifiable(privateKey);

  /// Versión del esquema en disco soportada por esta build.
  static const int currentSchemaVersion = 1;

  /// Único algoritmo soportado por la identidad local.
  static const String ed25519Algorithm = 'ed25519';

  final String deviceId;
  final List<int> publicKey;

  /// Semilla privada Ed25519. No debe salir de la capa de identidad.
  final List<int> privateKey;
  final String keyId;
  final DateTime createdAt;
  final String name;
  final int schemaVersion;
  final String algorithm;

  /// Huella pública: SHA-256 hex lowercase de [publicKey].
  String get fingerprint => keyId;

  /// Vista sin la clave privada, apta para outputs y presentation.
  PublicIdentity get publicIdentity => PublicIdentity(
    deviceId: deviceId,
    publicKey: publicKey,
    keyId: keyId,
    createdAt: createdAt,
    name: name,
    schemaVersion: schemaVersion,
    algorithm: algorithm,
  );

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
      'LocalIdentity(deviceId: $deviceId, keyId: $keyId, name: $name, '
      'privateKey: <redacted>)';
}
