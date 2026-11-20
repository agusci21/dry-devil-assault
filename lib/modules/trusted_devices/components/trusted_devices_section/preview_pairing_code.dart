// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math';

/// **PREVIEW**: código y fingerprint de ejemplo para la UI.
///
/// No hay criptografía real: el código se genera con [Random.secure] y la
/// huella es hex aleatorio. Sirve únicamente para recorrer el flujo de
/// vinculación antes de implementar el intercambio real. No persiste ni
/// autentica nada.
final class PreviewPairingCode {
  const PreviewPairingCode({required this.code, required this.fingerprint});

  /// Código de 6 dígitos que ambos operadores comparan.
  final String code;

  /// Huella hex de 64 caracteres (32 bytes aleatorios).
  final String fingerprint;

  /// Genera un par de preview listo para mostrar.
  static PreviewPairingCode generate({Random? random}) {
    final rng = random ?? Random.secure();
    return PreviewPairingCode(
      code: generateCode(rng),
      fingerprint: generateFingerprint(rng),
    );
  }

  /// Código de 6 dígitos con ceros a la izquierda.
  static String generateCode([Random? random]) {
    final rng = random ?? Random.secure();
    return rng.nextInt(1000000).toString().padLeft(6, '0');
  }

  /// Huella hex de 64 caracteres.
  static String generateFingerprint([Random? random]) {
    final rng = random ?? Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
