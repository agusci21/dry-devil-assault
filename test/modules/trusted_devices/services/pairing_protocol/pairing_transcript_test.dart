// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_signing_bytes.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript_codec.dart';

void main() {
  const crypto = CryptoEngine();

  List<int> fixedBytes(int seed) =>
      List<int>.generate(32, (index) => (seed + index) % 256);

  PairingTranscript transcript({
    String pairingId = '11111111-2222-4333-8444-555555555555',
    PairingTransport transport = PairingTransport.http,
    String initiatorDeviceId = 'device-a',
    List<int>? initiatorPublicKey,
    List<int>? initiatorNonce,
    String responderDeviceId = 'device-b',
    List<int>? responderPublicKey,
    List<int>? responderNonce,
    String sas = '012345',
  }) => PairingTranscript(
    pairingId: pairingId,
    transport: transport,
    initiatorDeviceId: initiatorDeviceId,
    initiatorPublicKey: initiatorPublicKey ?? fixedBytes(0),
    initiatorNonce: initiatorNonce ?? fixedBytes(40),
    responderDeviceId: responderDeviceId,
    responderPublicKey: responderPublicKey ?? fixedBytes(80),
    responderNonce: responderNonce ?? fixedBytes(120),
    sas: sas,
  );

  Map<String, dynamic> transcriptJson() =>
      jsonDecode(utf8.decode(PairingTranscriptCodec.encode(transcript())))
          as Map<String, dynamic>;

  String jsonWith(String key, Object? value) {
    final json = transcriptJson();
    json[key] = value;
    return jsonEncode(json);
  }

  void expectInvalid(Result<PairingTranscript> result) {
    expect(result, isA<Failure<PairingTranscript>>());
    final error = (result as Failure<PairingTranscript>).error;
    expect(error, isA<InvalidOperation>());
    expect(error.code, 'pairing_transcript_invalid');
  }

  void expectInvalidString(String source) =>
      expectInvalid(PairingTranscriptCodec.decodeString(source));

  group('PairingTranscriptCodec', () {
    test('round-trips encode/decode', () {
      final original = transcript();

      final decoded = PairingTranscriptCodec.decode(
        PairingTranscriptCodec.encode(original),
      );

      expect(decoded, isA<Success<PairingTranscript>>());
      expect((decoded as Success<PairingTranscript>).value, original);
    });

    test('encoding the same transcript twice is byte-identical', () {
      final first = PairingTranscriptCodec.encode(transcript());
      final second = PairingTranscriptCodec.encode(transcript());

      expect(first, second);
    });

    test('encoding keys are sorted deterministically', () {
      final json = jsonDecode(
        utf8.decode(PairingTranscriptCodec.encode(transcript())),
      ) as Map<String, dynamic>;
      final keys = json.keys.toList();

      expect(keys, List<String>.from(keys)..sort());
      expect(
        utf8.decode(PairingTranscriptCodec.encode(transcript())),
        isNot(contains(' ')),
      );
    });

    test('changing a field changes the encoded bytes', () {
      final base = PairingTranscriptCodec.encode(transcript());

      expect(
        PairingTranscriptCodec.encode(transcript(sas: '654321')),
        isNot(base),
      );
      expect(
        PairingTranscriptCodec.encode(
          transcript(transport: PairingTransport.bt),
        ),
        isNot(base),
      );
      expect(
        PairingTranscriptCodec.encode(
          transcript(responderDeviceId: 'device-c'),
        ),
        isNot(base),
      );
    });

    test('invalid JSON returns pairing_transcript_invalid', () {
      expectInvalidString('{');
      expectInvalidString('[]');
      expectInvalidString('"just a string"');
      expectInvalid(PairingTranscriptCodec.decode(const <int>[0xFF, 0xFE]));
    });

    test('invalid schema version is rejected', () {
      expectInvalidString(jsonWith('schema_version', 2));
      expectInvalidString(jsonWith('schema_version', '1'));
    });

    test('unknown transport is rejected', () {
      expectInvalidString(jsonWith('transport', 'usb'));
    });

    test('empty identifiers are rejected', () {
      expectInvalidString(jsonWith('pairing_id', ''));
      expectInvalidString(jsonWith('initiator_device_id', ''));
      expectInvalidString(jsonWith('responder_device_id', ''));
    });

    test('invalid base64 keys and nonces are rejected', () {
      expectInvalidString(jsonWith('initiator_public_key', '***'));
      expectInvalidString(jsonWith('responder_public_key', '***'));
      expectInvalidString(jsonWith('initiator_nonce', '***'));
      expectInvalidString(jsonWith('responder_nonce', '***'));
    });

    test('wrong key or nonce length is rejected', () {
      final short = base64Encode(List<int>.filled(31, 1));
      final long = base64Encode(List<int>.filled(33, 1));

      expectInvalidString(jsonWith('initiator_public_key', short));
      expectInvalidString(jsonWith('responder_public_key', long));
      expectInvalidString(jsonWith('initiator_nonce', short));
      expectInvalidString(jsonWith('responder_nonce', long));
    });

    test('invalid SAS is rejected', () {
      expectInvalidString(jsonWith('sas', '12345'));
      expectInvalidString(jsonWith('sas', '1234567'));
      expectInvalidString(jsonWith('sas', '12345a'));
      expectInvalidString(jsonWith('sas', ''));
    });
  });

  group('PairingSigningBytes', () {
    test('different domains produce different bytes', () {
      final subject = transcript();

      final request = PairingSigningBytes.forDomain(
        PairingDomain.request,
        subject,
      );
      final accept = PairingSigningBytes.forDomain(
        PairingDomain.accept,
        subject,
      );
      final confirm = PairingSigningBytes.forDomain(
        PairingDomain.confirm,
        subject,
      );

      expect(request, isNot(accept));
      expect(accept, isNot(confirm));
      expect(request, isNot(confirm));
    });

    test('payload starts with the domain prefix and separator', () {
      final subject = transcript();

      final bytes = PairingSigningBytes.forDomain(
        PairingDomain.request,
        subject,
      );

      expect(
        bytes.take(PairingDomain.request.wireName.length),
        utf8.encode(PairingDomain.request.wireName),
      );
      expect(bytes[PairingDomain.request.wireName.length], 0x0A);
    });

    test('Ed25519 signature verifies and tampering fails', () async {
      final keys = await crypto.generateKeyPair();
      final subject = transcript();
      final message = PairingSigningBytes.forDomain(
        PairingDomain.request,
        subject,
      );
      final signature = await crypto.sign(message, keys.privateKey);

      expect(await crypto.verify(keys.publicKey, message, signature), isTrue);

      final tampered = List<int>.from(message);
      tampered[tampered.length - 1] ^= 0xFF;
      expect(await crypto.verify(keys.publicKey, tampered, signature), isFalse);
    });
  });
}
