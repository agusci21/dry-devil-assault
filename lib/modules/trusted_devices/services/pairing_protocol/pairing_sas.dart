// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';

/// Derivación del SAS de 6 dígitos del pareo.
///
/// Ambos dispositivos llegan al mismo código sin depender del reloj:
/// - IKM: las dos claves públicas ordenadas lexicográficamente por bytes.
/// - salt: `utf8(pairingId)`.
/// - info: `"DD-PAIR-SAS-v1" 0x00 transport 0x00 initiatorNonce responderNonce`.
///
/// HKDF-SHA256 produce 4 bytes; se interpretan big-endian como uint32 y se
/// reducen a 6 dígitos. El orden de las claves no altera el resultado, pero un
/// nonce intercambiado sí: los nonces conservan su rol.
abstract final class PairingSas {
  static const String infoLabel = 'DD-PAIR-SAS-v1';

  static const int _sasBytes = 4;
  static const int _sasModulus = 1000000;
  static const int _separator = 0x00;

  /// Deriva el SAS del [transcript] con [crypto].
  static String derive({
    required ICryptoEngine crypto,
    required PairingTranscript transcript,
  }) {
    final keys = <List<int>>[
      transcript.initiatorPublicKey,
      transcript.responderPublicKey,
    ]..sort(_compareBytes);

    final ikm = <int>[...keys[0], ...keys[1]];
    final info = <int>[
      ...utf8.encode(infoLabel),
      _separator,
      ...utf8.encode(transcript.transport.wireName),
      _separator,
      ...transcript.initiatorNonce,
      ...transcript.responderNonce,
    ];

    final derived = crypto.hkdfSha256(
      ikm: ikm,
      salt: utf8.encode(transcript.pairingId),
      info: info,
      length: _sasBytes,
    );
    final value =
        (derived[0] << 24) |
        (derived[1] << 16) |
        (derived[2] << 8) |
        derived[3];
    return (value % _sasModulus).toString().padLeft(6, '0');
  }

  static int _compareBytes(List<int> a, List<int> b) {
    final shared = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < shared; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return a.length.compareTo(b.length);
  }
}
