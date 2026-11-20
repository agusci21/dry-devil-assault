// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Datos canónicos que ambos dispositivos firman y muestran como SAS.
///
/// No incluye timestamps: el pareo no depende del reloj y el mismo contenido
/// produce el mismo SAS en ambos lados. Las claves públicas y los nonces no son
/// secretos, pero [toString] no los vuelca.
///
/// Este objeto no contiene firmas; las firmas viajan aparte y se calculan con
/// `PairingSigningBytes.forDomain`.
final class PairingTranscript extends Equatable {
  PairingTranscript({
    required this.pairingId,
    required this.transport,
    required this.initiatorDeviceId,
    required List<int> initiatorPublicKey,
    required List<int> initiatorNonce,
    required this.responderDeviceId,
    required List<int> responderPublicKey,
    required List<int> responderNonce,
    required this.sas,
    this.schemaVersion = currentSchemaVersion,
  }) : initiatorPublicKey = List<int>.unmodifiable(initiatorPublicKey),
       initiatorNonce = List<int>.unmodifiable(initiatorNonce),
       responderPublicKey = List<int>.unmodifiable(responderPublicKey),
       responderNonce = List<int>.unmodifiable(responderNonce);

  /// Versión del transcript soportada por esta build.
  static const int currentSchemaVersion = 1;

  /// GUID del pareo, elegido por el iniciador.
  final String pairingId;
  final PairingTransport transport;
  final String initiatorDeviceId;

  /// Clave pública Ed25519 del iniciador (32 bytes).
  final List<int> initiatorPublicKey;

  /// Nonce de 32 bytes generado por el iniciador.
  final List<int> initiatorNonce;
  final String responderDeviceId;

  /// Clave pública Ed25519 del respondedor (32 bytes).
  final List<int> responderPublicKey;

  /// Nonce de 32 bytes generado por el respondedor.
  final List<int> responderNonce;

  /// Código de 6 dígitos derivado de las claves y los nonces.
  final String sas;
  final int schemaVersion;

  @override
  List<Object?> get props => [
    schemaVersion,
    pairingId,
    transport,
    initiatorDeviceId,
    initiatorPublicKey,
    initiatorNonce,
    responderDeviceId,
    responderPublicKey,
    responderNonce,
    sas,
  ];

  @override
  String toString() =>
      'PairingTranscript(pairingId: $pairingId, '
      'transport: ${transport.wireName}, '
      'initiator: $initiatorDeviceId, responder: $responderDeviceId, '
      'sas: $sas)';
}
