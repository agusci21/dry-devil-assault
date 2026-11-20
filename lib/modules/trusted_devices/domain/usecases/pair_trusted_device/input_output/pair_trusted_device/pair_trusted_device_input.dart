// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Entrada de `PairTrustedDevice`.
///
/// Ambas confirmaciones deben ser `true`: la local (el operador de este equipo
/// acepta) y la remota (el otro equipo aceptó). El código de 6 dígitos y el
/// fingerprint se comparan fuera de este contrato.
final class PairTrustedDeviceInput {
  const PairTrustedDeviceInput({
    required this.transport,
    required this.label,
    required this.code,
    required this.fingerprint,
    required this.localConfirmed,
    required this.remoteConfirmed,
  });

  final TrustTransport transport;
  final String label;

  /// Código de 6 dígitos que ambos operadores comparan.
  final String code;

  /// Huella hex de 64 caracteres (SHA-256 del material de identidad).
  final String fingerprint;
  final bool localConfirmed;
  final bool remoteConfirmed;
}
