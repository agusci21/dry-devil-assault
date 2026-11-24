// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';

/// Primer mensaje del pareo: el iniciador propone la sesión.
///
/// No contiene secretos: claves públicas, nonces y endpoints son datos que se
/// intercambian por el transporte. La [signature] cubre los bytes canónicos de
/// este sobre con el dominio `request`; el codec no la calcula ni la verifica.
final class PairingRequestPayload extends Equatable {
  PairingRequestPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.pairingId,
    required this.transport,
    required this.initiatorDeviceId,
    required this.initiatorName,
    required List<int> initiatorPublicKey,
    required List<int> initiatorNonce,
    required List<TrustedEndpoint> initiatorEndpoints,
    List<int>? signature,
    this.initiatorRole,
  }) : initiatorPublicKey = List<int>.unmodifiable(initiatorPublicKey),
       initiatorNonce = List<int>.unmodifiable(initiatorNonce),
       initiatorEndpoints = List<TrustedEndpoint>.unmodifiable(
         initiatorEndpoints,
       ),
       signature = signature == null ? null : List<int>.unmodifiable(signature);

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String pairingId;
  final PairingTransport transport;
  final String initiatorDeviceId;
  final String initiatorName;

  /// Clave pública Ed25519 del iniciador (32 bytes).
  final List<int> initiatorPublicKey;

  /// Nonce de 32 bytes generado por el iniciador.
  final List<int> initiatorNonce;

  /// Direcciones por las que el respondedor puede devolver la aceptación.
  final List<TrustedEndpoint> initiatorEndpoints;

  /// Firma Ed25519 de 64 bytes o `null` si el sobre aún no se firmó.
  final List<int>? signature;

  /// Rol declarado por el iniciador. `null` cuando el peer es una build vieja
  /// que no envía el campo: en ese caso el request firma igual que antes.
  final TrustedDeviceRole? initiatorRole;

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  PairingRequestPayload copyWith({List<int>? signature}) =>
      PairingRequestPayload(
        schemaVersion: schemaVersion,
        pairingId: pairingId,
        transport: transport,
        initiatorDeviceId: initiatorDeviceId,
        initiatorName: initiatorName,
        initiatorPublicKey: initiatorPublicKey,
        initiatorNonce: initiatorNonce,
        initiatorEndpoints: initiatorEndpoints,
        signature: signature ?? this.signature,
        initiatorRole: initiatorRole,
      );

  @override
  List<Object?> get props => [
    schemaVersion,
    pairingId,
    transport,
    initiatorDeviceId,
    initiatorName,
    initiatorPublicKey,
    initiatorNonce,
    initiatorEndpoints,
    signature,
    initiatorRole,
  ];

  @override
  String toString() =>
      'PairingRequestPayload(pairingId: $pairingId, '
      'transport: ${transport.wireName}, initiator: $initiatorDeviceId, '
      'initiatorRole: ${initiatorRole?.wireName ?? 'peer'}, '
      'signed: ${signature != null})';
}

/// Respuesta del respondedor al [PairingRequestPayload].
///
/// [requestDigest] ata la aceptación a los bytes exactos del request firmado;
/// [sas] es el código de 6 dígitos que el operador compara en ambos equipos.
final class PairingAcceptPayload extends Equatable {
  PairingAcceptPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.pairingId,
    required this.transport,
    required this.responderDeviceId,
    required this.responderName,
    required List<int> responderPublicKey,
    required List<int> responderNonce,
    required List<TrustedEndpoint> responderEndpoints,
    required this.requestDigest,
    required this.sas,
    List<int>? signature,
  }) : responderPublicKey = List<int>.unmodifiable(responderPublicKey),
       responderNonce = List<int>.unmodifiable(responderNonce),
       responderEndpoints = List<TrustedEndpoint>.unmodifiable(
         responderEndpoints,
       ),
       signature = signature == null ? null : List<int>.unmodifiable(signature);

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String pairingId;
  final PairingTransport transport;
  final String responderDeviceId;
  final String responderName;

  /// Clave pública Ed25519 del respondedor (32 bytes).
  final List<int> responderPublicKey;

  /// Nonce de 32 bytes generado por el respondedor.
  final List<int> responderNonce;

  /// Direcciones por las que el iniciador puede confirmar.
  final List<TrustedEndpoint> responderEndpoints;

  /// SHA-256 hex lowercase de los bytes exactos del request firmado.
  final String requestDigest;

  /// Código de comparación de 6 dígitos.
  final String sas;

  /// Firma Ed25519 de 64 bytes o `null` si el sobre aún no se firmó.
  final List<int>? signature;

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  PairingAcceptPayload copyWith({List<int>? signature}) => PairingAcceptPayload(
    schemaVersion: schemaVersion,
    pairingId: pairingId,
    transport: transport,
    responderDeviceId: responderDeviceId,
    responderName: responderName,
    responderPublicKey: responderPublicKey,
    responderNonce: responderNonce,
    responderEndpoints: responderEndpoints,
    requestDigest: requestDigest,
    sas: sas,
    signature: signature ?? this.signature,
  );

  @override
  List<Object?> get props => [
    schemaVersion,
    pairingId,
    transport,
    responderDeviceId,
    responderName,
    responderPublicKey,
    responderNonce,
    responderEndpoints,
    requestDigest,
    sas,
    signature,
  ];

  @override
  String toString() =>
      'PairingAcceptPayload(pairingId: $pairingId, '
      'transport: ${transport.wireName}, responder: $responderDeviceId, '
      'sas: $sas, signed: ${signature != null})';
}

/// Confirmación firmada de una de las partes.
///
/// La firma NO cubre el JSON de este sobre: cubre el transcript completo con
/// `PairingSigningBytes.forDomain(PairingDomain.confirm, transcript)`. El codec
/// solo serializa `pairingId`, `role` y `signature`.
final class PairingConfirmPayload extends Equatable {
  PairingConfirmPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.pairingId,
    required this.role,
    required List<int> signature,
  }) : signature = List<int>.unmodifiable(signature);

  /// Versión del sobre soportada por esta build.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String pairingId;
  final PairingRole role;

  /// Firma Ed25519 de 64 bytes sobre el transcript con dominio `confirm`.
  final List<int> signature;

  /// Devuelve una copia con otra firma; el resto de los campos no cambia.
  PairingConfirmPayload copyWith({List<int>? signature}) =>
      PairingConfirmPayload(
        schemaVersion: schemaVersion,
        pairingId: pairingId,
        role: role,
        signature: signature ?? this.signature,
      );

  @override
  List<Object?> get props => [schemaVersion, pairingId, role, signature];

  @override
  String toString() =>
      'PairingConfirmPayload(pairingId: $pairingId, '
      'role: ${role.wireName}, signature: <redacted>)';
}
