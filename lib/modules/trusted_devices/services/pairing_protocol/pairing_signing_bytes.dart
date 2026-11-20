// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript_codec.dart';

/// Bytes que se firman con Ed25519 en cada etapa del pareo.
///
/// Formato: `utf8(domain.wireName) + 0x0A + PairingTranscriptCodec.encode(...)`.
/// El prefijo de dominio impide reutilizar una firma en otra etapa; el
/// transcript canónico aporta el contenido. La firma no forma parte del
/// mensaje firmado.
abstract final class PairingSigningBytes {
  static const int _separator = 0x0A;

  /// Construye el mensaje firmado de [domain] sobre [transcript].
  static List<int> forDomain(
    PairingDomain domain,
    PairingTranscript transcript,
  ) => <int>[
    ...utf8.encode(domain.wireName),
    _separator,
    ...PairingTranscriptCodec.encode(transcript),
  ];
}
