// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math';

import 'package:cryptography/cryptography.dart' as cryptography;
import 'package:cryptography/dart.dart' as dart_crypto;

import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';

/// [ICryptoEngine] sobre `package:cryptography` y `dart:math`.
///
/// HKDF se implementa con HMAC-SHA256 síncrono (RFC 5869): la interfaz expone
/// `hkdfSha256` síncrono y `Hkdf.deriveKey` es asíncrono. La implementación usa
/// `DartHmac.sha256()` de la misma dependencia, sin paquetes nuevos.
final class CryptoEngine implements ICryptoEngine {
  const CryptoEngine();

  static const int _sha256Length = 32;
  static const int _maxHkdfLength = 255 * _sha256Length;
  static const int _curve25519Length = 32;
  static const int _aesGcmKeyLength = 32;
  static const int _aesGcmNonceLength = 12;

  @override
  Future<CryptoKeyPair> generateKeyPair() async {
    final keyPair = await cryptography.Ed25519().newKeyPair();
    final privateKey = await keyPair.extractPrivateKeyBytes();
    final publicKey = await keyPair.extractPublicKey();
    return CryptoKeyPair(publicKey: publicKey.bytes, privateKey: privateKey);
  }

  @override
  Future<CryptoKeyPair> generateX25519KeyPair() async {
    final keyPair = await cryptography.X25519().newKeyPair();
    final privateKey = await keyPair.extractPrivateKeyBytes();
    final publicKey = await keyPair.extractPublicKey();
    return CryptoKeyPair(publicKey: publicKey.bytes, privateKey: privateKey);
  }

  @override
  Future<List<int>> x25519SharedSecret({
    required List<int> privateKey,
    required List<int> peerPublicKey,
  }) async {
    if (privateKey.length != _curve25519Length) {
      throw ArgumentError.value(
        privateKey.length,
        'privateKey',
        'X25519 private key must be 32 bytes',
      );
    }
    if (peerPublicKey.length != _curve25519Length) {
      throw ArgumentError.value(
        peerPublicKey.length,
        'peerPublicKey',
        'X25519 public key must be 32 bytes',
      );
    }

    final algorithm = cryptography.X25519();
    final keyPair = await algorithm.newKeyPairFromSeed(
      List<int>.from(privateKey),
    );
    final secretKey = await algorithm.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey: cryptography.SimplePublicKey(
        List<int>.from(peerPublicKey),
        type: cryptography.KeyPairType.x25519,
      ),
    );
    return secretKey.extractBytes();
  }

  @override
  Future<CryptoAeadResult> encryptAesGcm({
    required List<int> key,
    required List<int> nonce,
    required List<int> plaintext,
    required List<int> aad,
  }) async {
    if (key.length != _aesGcmKeyLength) {
      throw ArgumentError.value(
        key.length,
        'key',
        'AES-256-GCM key must be 32 bytes',
      );
    }
    if (nonce.length != _aesGcmNonceLength) {
      throw ArgumentError.value(
        nonce.length,
        'nonce',
        'AES-GCM nonce must be 12 bytes',
      );
    }

    final algorithm = cryptography.AesGcm.with256bits();
    final secretBox = await algorithm.encrypt(
      List<int>.from(plaintext),
      secretKey: cryptography.SecretKey(List<int>.from(key)),
      nonce: List<int>.from(nonce),
      aad: List<int>.from(aad),
    );
    return CryptoAeadResult(
      ciphertext: secretBox.cipherText,
      mac: secretBox.mac.bytes,
    );
  }

  @override
  Future<List<int>?> decryptAesGcm({
    required List<int> key,
    required List<int> nonce,
    required List<int> ciphertext,
    required List<int> mac,
    required List<int> aad,
  }) async {
    // Clave/nonce/MAC llegan de la red: cualquier dato malformado, incluida
    // una longitud incorrecta, se trata como autenticación fallida.
    try {
      final algorithm = cryptography.AesGcm.with256bits();
      final secretBox = cryptography.SecretBox(
        List<int>.from(ciphertext),
        nonce: List<int>.from(nonce),
        mac: cryptography.Mac(List<int>.from(mac)),
      );
      return await algorithm.decrypt(
        secretBox,
        secretKey: cryptography.SecretKey(List<int>.from(key)),
        aad: List<int>.from(aad),
      );
    } on cryptography.SecretBoxAuthenticationError {
      return null;
    } on Object {
      return null;
    }
  }

  @override
  Future<List<int>> sign(List<int> message, List<int> privateKey) async {
    final algorithm = cryptography.Ed25519();
    final keyPair = await algorithm.newKeyPairFromSeed(privateKey);
    final signature = await algorithm.sign(message, keyPair: keyPair);
    return signature.bytes;
  }

  @override
  Future<bool> verify(
    List<int> publicKey,
    List<int> message,
    List<int> signature,
  ) async {
    try {
      final algorithm = cryptography.Ed25519();
      final verified = await algorithm.verify(
        message,
        signature: cryptography.Signature(
          List<int>.from(signature),
          publicKey: cryptography.SimplePublicKey(
            List<int>.from(publicKey),
            type: cryptography.KeyPairType.ed25519,
          ),
        ),
      );
      return verified;
    } on Object {
      // Firma malformada, longitud incorrecta o clave inválida: no es válida.
      return false;
    }
  }

  @override
  String sha256Hex(List<int> bytes) {
    final digest = const dart_crypto.DartSha256().hashSync(bytes).bytes;
    return _toHex(digest);
  }

  @override
  List<int> hkdfSha256({
    required List<int> ikm,
    required List<int> salt,
    required List<int> info,
    required int length,
  }) {
    if (length < 0) {
      throw ArgumentError.value(length, 'length', 'must be non-negative');
    }
    if (length > _maxHkdfLength) {
      throw ArgumentError.value(length, 'length', 'HKDF-SHA256 max is 8160');
    }

    final hmac = dart_crypto.DartHmac.sha256();
    final effectiveSalt = salt.isEmpty
        ? List<int>.filled(_sha256Length, 0)
        : salt;
    final pseudoRandomKey = _hmac(hmac, key: effectiveSalt, message: ikm);

    if (length == 0) return const <int>[];

    final output = <int>[];
    var previous = const <int>[];
    for (var counter = 1; output.length < length; counter++) {
      final block = _hmac(
        hmac,
        key: pseudoRandomKey,
        message: <int>[...previous, ...info, counter],
      );
      output.addAll(block);
      previous = block;
    }
    return List<int>.unmodifiable(output.sublist(0, length));
  }

  @override
  List<int> randomBytes(int length) {
    if (length < 0) {
      throw ArgumentError.value(length, 'length', 'must be non-negative');
    }
    final random = Random.secure();
    return List<int>.generate(
      length,
      (_) => random.nextInt(256),
      growable: false,
    );
  }

  @override
  String guidV4() {
    final bytes = randomBytes(16);
    bytes[6] = (bytes[6] & 0x0F) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3F) | 0x80; // variant RFC 4122
    final hex = _toHex(bytes);
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  static List<int> _hmac(
    dart_crypto.DartHmac hmac, {
    required List<int> key,
    required List<int> message,
  }) {
    return hmac
        .calculateMacSync(
          message,
          secretKeyData: cryptography.SecretKeyData(key),
          nonce: const <int>[],
        )
        .bytes;
  }

  static String _toHex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
