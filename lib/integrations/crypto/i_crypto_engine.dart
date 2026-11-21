// SPDX-License-Identifier: AGPL-3.0-or-later

/// Par de claves Ed25519/X25519 en bytes crudos.
///
/// Sirve tanto para Ed25519 como para X25519. [privateKey] es la semilla
/// privada de 32 bytes y [publicKey] la clave pública de 32 bytes. No debe
/// loguearse ni persistirse en claro fuera del almacén de identidad con
/// permisos `0600`.
final class CryptoKeyPair {
  CryptoKeyPair({required List<int> publicKey, required List<int> privateKey})
    : publicKey = List<int>.unmodifiable(publicKey),
      privateKey = List<int>.unmodifiable(privateKey);

  final List<int> publicKey;
  final List<int> privateKey;

  @override
  String toString() =>
      'CryptoKeyPair(publicKey: <redacted>, privateKey: <redacted>)';
}

/// Resultado de cifrar con AES-256-GCM.
///
/// [ciphertext] y [mac] son inmutables. No debe loguearse ni persistirse en
/// claro; el [toString] no expone bytes.
final class CryptoAeadResult {
  CryptoAeadResult({required List<int> ciphertext, required List<int> mac})
    : ciphertext = List<int>.unmodifiable(ciphertext),
      mac = List<int>.unmodifiable(mac);

  final List<int> ciphertext;
  final List<int> mac;

  @override
  String toString() =>
      'CryptoAeadResult(ciphertext: <redacted>, mac: <redacted>)';
}

/// Operaciones criptográficas compartidas por app y daemon.
///
/// Es una integración pura (`dart:io`/`dart:math` + `cryptography`), sin
/// Flutter ni estado de presentación. [verify] devuelve `false` ante una firma
/// inválida: no usa excepciones para control de flujo.
abstract interface class ICryptoEngine {
  /// Genera un par Ed25519 nuevo.
  Future<CryptoKeyPair> generateKeyPair();

  /// Genera un par X25519 nuevo.
  Future<CryptoKeyPair> generateX25519KeyPair();

  /// Secreto compartido X25519 (32 bytes).
  Future<List<int>> x25519SharedSecret({
    required List<int> privateKey,
    required List<int> peerPublicKey,
  });

  /// Cifra con AES-256-GCM.
  Future<CryptoAeadResult> encryptAesGcm({
    required List<int> key,
    required List<int> nonce,
    required List<int> plaintext,
    required List<int> aad,
  });

  /// Descifra AES-256-GCM; devuelve null si la autenticación falla.
  Future<List<int>?> decryptAesGcm({
    required List<int> key,
    required List<int> nonce,
    required List<int> ciphertext,
    required List<int> mac,
    required List<int> aad,
  });

  /// Firma [message] con la semilla privada Ed25519 [privateKey].
  Future<List<int>> sign(List<int> message, List<int> privateKey);

  /// Verifica [signature] de [message] con [publicKey].
  Future<bool> verify(
    List<int> publicKey,
    List<int> message,
    List<int> signature,
  );

  /// SHA-256 de [bytes] como hex lowercase de 64 caracteres.
  String sha256Hex(List<int> bytes);

  /// HKDF-SHA256 (RFC 5869) síncrono.
  List<int> hkdfSha256({
    required List<int> ikm,
    required List<int> salt,
    required List<int> info,
    required int length,
  });

  /// [length] bytes del CSPRNG del sistema.
  List<int> randomBytes(int length);

  /// GUID v4 con bits de versión y variante correctos.
  String guidV4();
}
