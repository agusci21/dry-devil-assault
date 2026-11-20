// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_sas.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';

void main() {
  const crypto = CryptoEngine();

  final keyA = List<int>.generate(32, (index) => index);
  final keyB = List<int>.generate(32, (index) => 255 - index);
  final nonceI = List<int>.generate(32, (index) => (index * 3) % 256);
  final nonceR = List<int>.generate(32, (index) => (index * 7 + 1) % 256);

  PairingTranscript transcript({
    PairingTransport transport = PairingTransport.http,
    List<int>? initiatorPublicKey,
    List<int>? responderPublicKey,
    List<int>? initiatorNonce,
    List<int>? responderNonce,
    String sas = '000000',
  }) => PairingTranscript(
    pairingId: '77777777-8888-4999-8aaa-bbbbbbbbbbbb',
    transport: transport,
    initiatorDeviceId: 'device-a',
    initiatorPublicKey: initiatorPublicKey ?? keyA,
    initiatorNonce: initiatorNonce ?? nonceI,
    responderDeviceId: 'device-b',
    responderPublicKey: responderPublicKey ?? keyB,
    responderNonce: responderNonce ?? nonceR,
    sas: sas,
  );

  String derive(PairingTranscript subject) =>
      PairingSas.derive(crypto: crypto, transcript: subject);

  final sasPattern = RegExp(r'^\d{6}$');

  test('both sides derive the same SAS', () {
    final initiatorSide = derive(transcript());
    final responderSide = derive(transcript());

    expect(initiatorSide, responderSide);
    expect(initiatorSide, matches(sasPattern));
  });

  test('swapping the public key order yields the same SAS', () {
    final straight = derive(transcript());
    final swapped = derive(
      transcript(initiatorPublicKey: keyB, responderPublicKey: keyA),
    );

    expect(swapped, straight);
  });

  test('changing the initiator nonce changes the SAS', () {
    final other = List<int>.from(nonceI)..[0] ^= 0xFF;

    expect(
      derive(transcript(initiatorNonce: other)),
      isNot(derive(transcript())),
    );
  });

  test('changing the responder nonce changes the SAS', () {
    final other = List<int>.from(nonceR)..[0] ^= 0xFF;

    expect(
      derive(transcript(responderNonce: other)),
      isNot(derive(transcript())),
    );
  });

  test('swapping the nonces changes the SAS', () {
    expect(
      derive(transcript(initiatorNonce: nonceR, responderNonce: nonceI)),
      isNot(derive(transcript())),
    );
  });

  test('changing the transport changes the SAS', () {
    expect(
      derive(transcript(transport: PairingTransport.bt)),
      isNot(derive(transcript())),
    );
  });

  test('changing a public key changes the SAS', () {
    final other = List<int>.from(keyA)..[31] ^= 0xFF;

    expect(
      derive(transcript(initiatorPublicKey: other)),
      isNot(derive(transcript())),
    );
  });

  test('SAS is always six digits', () {
    final subjects = <PairingTranscript>[
      transcript(),
      transcript(transport: PairingTransport.bt),
      transcript(initiatorNonce: List<int>.filled(32, 0)),
      transcript(responderNonce: List<int>.filled(32, 255)),
      transcript(initiatorPublicKey: List<int>.filled(32, 0)),
    ];

    for (final subject in subjects) {
      expect(derive(subject), matches(sasPattern));
    }
  });
}
