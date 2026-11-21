// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';

void main() {
  const engine = CryptoEngine();

  group('Ed25519', () {
    late CryptoKeyPair keys;

    setUpAll(() async {
      keys = await engine.generateKeyPair();
    });

    test('signs and verifies the same message', () async {
      final message = utf8.encode('dry-devil/trust/v1');

      final signature = await engine.sign(message, keys.privateKey);

      expect(signature, isNotEmpty);
      expect(await engine.verify(keys.publicKey, message, signature), isTrue);
    });

    test('rejects an altered signature', () async {
      final message = utf8.encode('dry-devil/trust/v1');
      final signature = await engine.sign(message, keys.privateKey);
      final tampered = List<int>.from(signature)..[0] ^= 0x01;

      expect(await engine.verify(keys.publicKey, message, tampered), isFalse);
    });

    test('rejects an altered message', () async {
      final signature = await engine.sign(
        utf8.encode('message-a'),
        keys.privateKey,
      );

      expect(
        await engine.verify(
          keys.publicKey,
          utf8.encode('message-b'),
          signature,
        ),
        isFalse,
      );
    });
  });

  group('sha256Hex', () {
    test('matches the SHA-256 vector for "abc"', () {
      expect(
        engine.sha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('is deterministic, lowercase and 64 characters long', () {
      final first = engine.sha256Hex(utf8.encode('dry-devil'));
      final second = engine.sha256Hex(utf8.encode('dry-devil'));

      expect(first, second);
      expect(first, matches(RegExp(r'^[0-9a-f]{64}$')));
    });
  });

  group('hkdfSha256', () {
    test('matches RFC 5869 test case 1', () {
      // RFC 5869, appendix A.1.
      final okm = engine.hkdfSha256(
        ikm: List<int>.filled(22, 0x0b),
        salt: const <int>[
          0x00,
          0x01,
          0x02,
          0x03,
          0x04,
          0x05,
          0x06,
          0x07,
          0x08,
          0x09,
          0x0a,
          0x0b,
          0x0c,
        ],
        info: const <int>[
          0xf0,
          0xf1,
          0xf2,
          0xf3,
          0xf4,
          0xf5,
          0xf6,
          0xf7,
          0xf8,
          0xf9,
        ],
        length: 42,
      );

      expect(
        _toHex(okm),
        '3cb25f25faacd57a90434f64d0362f2a'
        '2d2d0a90cf1a5a4c5db02d56ecc4c5bf'
        '34007208d5b887185865',
      );
    });

    test('returns an empty list for length 0', () {
      expect(
        engine.hkdfSha256(
          ikm: const <int>[1, 2, 3],
          salt: const <int>[4],
          info: const <int>[5],
          length: 0,
        ),
        isEmpty,
      );
    });
  });

  group('guidV4', () {
    test('sets version 4 and the RFC 4122 variant', () {
      final guid = engine.guidV4();

      expect(
        guid,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
            r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(guid[14], '4');
      expect(guid[19], anyOf('8', '9', 'a', 'b'));
    });
  });

  group('X25519', () {
    test('Alice and Bob derive the same shared secret', () async {
      final alice = await engine.generateX25519KeyPair();
      final bob = await engine.generateX25519KeyPair();

      expect(alice.privateKey, hasLength(32));
      expect(alice.publicKey, hasLength(32));
      expect(bob.privateKey, hasLength(32));
      expect(bob.publicKey, hasLength(32));

      final aliceSecret = await engine.x25519SharedSecret(
        privateKey: alice.privateKey,
        peerPublicKey: bob.publicKey,
      );
      final bobSecret = await engine.x25519SharedSecret(
        privateKey: bob.privateKey,
        peerPublicKey: alice.publicKey,
      );

      expect(aliceSecret, hasLength(32));
      expect(bobSecret, aliceSecret);
    });

    test('a different private key derives a different secret', () async {
      final alice = await engine.generateX25519KeyPair();
      final bob = await engine.generateX25519KeyPair();
      final eve = await engine.generateX25519KeyPair();

      final aliceSecret = await engine.x25519SharedSecret(
        privateKey: alice.privateKey,
        peerPublicKey: bob.publicKey,
      );
      final eveSecret = await engine.x25519SharedSecret(
        privateKey: eve.privateKey,
        peerPublicKey: bob.publicKey,
      );

      expect(eveSecret, isNot(aliceSecret));
    });
  });

  group('AES-256-GCM', () {
    final key = List<int>.generate(32, (index) => index);
    final nonce = List<int>.generate(12, (index) => 0xa0 + index);
    final aad = utf8.encode('dry-devil/provisioning/v1');
    final plaintext = utf8.encode('{"token":"provisioning","nonce":1}');

    test('round-trips with AAD', () async {
      final result = await engine.encryptAesGcm(
        key: key,
        nonce: nonce,
        plaintext: plaintext,
        aad: aad,
      );

      expect(result.ciphertext, hasLength(plaintext.length));
      expect(result.mac, hasLength(16));
      expect(
        await engine.decryptAesGcm(
          key: key,
          nonce: nonce,
          ciphertext: result.ciphertext,
          mac: result.mac,
          aad: aad,
        ),
        plaintext,
      );
    });

    test('returns null when the nonce is altered', () async {
      final result = await engine.encryptAesGcm(
        key: key,
        nonce: nonce,
        plaintext: plaintext,
        aad: aad,
      );
      final alteredNonce = List<int>.from(nonce)..[0] ^= 0x01;

      expect(
        await engine.decryptAesGcm(
          key: key,
          nonce: alteredNonce,
          ciphertext: result.ciphertext,
          mac: result.mac,
          aad: aad,
        ),
        isNull,
      );
    });

    test('returns null when the ciphertext is altered', () async {
      final result = await engine.encryptAesGcm(
        key: key,
        nonce: nonce,
        plaintext: plaintext,
        aad: aad,
      );
      final alteredCiphertext = List<int>.from(result.ciphertext)..[0] ^= 0x01;

      expect(
        await engine.decryptAesGcm(
          key: key,
          nonce: nonce,
          ciphertext: alteredCiphertext,
          mac: result.mac,
          aad: aad,
        ),
        isNull,
      );
    });

    test('returns null when the AAD is altered', () async {
      final result = await engine.encryptAesGcm(
        key: key,
        nonce: nonce,
        plaintext: plaintext,
        aad: aad,
      );
      final alteredAad = List<int>.from(aad)..[0] ^= 0x01;

      expect(
        await engine.decryptAesGcm(
          key: key,
          nonce: nonce,
          ciphertext: result.ciphertext,
          mac: result.mac,
          aad: alteredAad,
        ),
        isNull,
      );
    });

    test('returns null when the MAC is altered', () async {
      final result = await engine.encryptAesGcm(
        key: key,
        nonce: nonce,
        plaintext: plaintext,
        aad: aad,
      );
      final alteredMac = List<int>.from(result.mac)..[0] ^= 0x01;

      expect(
        await engine.decryptAesGcm(
          key: key,
          nonce: nonce,
          ciphertext: result.ciphertext,
          mac: alteredMac,
          aad: aad,
        ),
        isNull,
      );
    });
  });

  group('randomBytes', () {
    test('returns the requested length with byte values', () {
      for (final length in <int>[0, 1, 16, 32]) {
        final bytes = engine.randomBytes(length);

        expect(bytes, hasLength(length));
        expect(bytes.every((byte) => byte >= 0 && byte <= 255), isTrue);
      }
    });
  });
}

String _toHex(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
