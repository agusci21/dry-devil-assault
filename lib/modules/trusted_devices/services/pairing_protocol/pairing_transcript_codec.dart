// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:collection';
import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';

/// JSON canónico de [PairingTranscript].
///
/// [encode] es determinista: claves ordenadas con `SplayTreeMap`, sin espacios
/// y con los mismos valores en cada ejecución. Esos bytes son los que se
/// firman (prefijados por el dominio) y los que alimentan el SAS. Las firmas no
/// viajan en este JSON.
abstract final class PairingTranscriptCodec {
  /// Código estable de error para cualquier transcript malformado.
  static const String invalidCode = 'pairing_transcript_invalid';

  static const int _keyLength = 32;
  static const int _nonceLength = 32;

  static final RegExp _sasPattern = RegExp(r'^\d{6}$');

  /// Serializa [transcript] a UTF-8 canónico.
  static List<int> encode(PairingTranscript transcript) {
    final canonical = SplayTreeMap<String, Object?>.from(<String, Object?>{
      'schema_version': transcript.schemaVersion,
      'pairing_id': transcript.pairingId,
      'transport': transcript.transport.wireName,
      'initiator_device_id': transcript.initiatorDeviceId,
      'initiator_public_key': base64Encode(transcript.initiatorPublicKey),
      'initiator_nonce': base64Encode(transcript.initiatorNonce),
      'responder_device_id': transcript.responderDeviceId,
      'responder_public_key': base64Encode(transcript.responderPublicKey),
      'responder_nonce': base64Encode(transcript.responderNonce),
      'sas': transcript.sas,
    });
    return utf8.encode(jsonEncode(canonical));
  }

  /// Decodifica y valida bytes UTF-8 de un transcript.
  static Result<PairingTranscript> decode(List<int> bytes) {
    final String source;
    try {
      source = utf8.decode(bytes);
    } on FormatException {
      return _invalid();
    }
    return decodeString(source);
  }

  /// Decodifica y valida un transcript en JSON.
  static Result<PairingTranscript> decodeString(String source) {
    final Object? parsed;
    try {
      parsed = jsonDecode(source);
    } on FormatException {
      return _invalid();
    }
    if (parsed is! Map<String, dynamic>) return _invalid();

    final schemaVersion = parsed['schema_version'];
    if (schemaVersion is! int ||
        schemaVersion != PairingTranscript.currentSchemaVersion) {
      return _invalid();
    }

    final pairingId = _readNonEmpty(parsed, 'pairing_id');
    if (pairingId == null) return _invalid();

    final transportName = _readNonEmpty(parsed, 'transport');
    final transport = transportName == null
        ? null
        : PairingTransport.tryParse(transportName);
    if (transport == null) return _invalid();

    final initiatorDeviceId = _readNonEmpty(parsed, 'initiator_device_id');
    final responderDeviceId = _readNonEmpty(parsed, 'responder_device_id');
    if (initiatorDeviceId == null || responderDeviceId == null) {
      return _invalid();
    }

    final initiatorPublicKey = _readFixedBytes(
      parsed,
      'initiator_public_key',
      _keyLength,
    );
    final responderPublicKey = _readFixedBytes(
      parsed,
      'responder_public_key',
      _keyLength,
    );
    if (initiatorPublicKey == null || responderPublicKey == null) {
      return _invalid();
    }

    final initiatorNonce = _readFixedBytes(
      parsed,
      'initiator_nonce',
      _nonceLength,
    );
    final responderNonce = _readFixedBytes(
      parsed,
      'responder_nonce',
      _nonceLength,
    );
    if (initiatorNonce == null || responderNonce == null) {
      return _invalid();
    }

    final sas = _readNonEmpty(parsed, 'sas');
    if (sas == null || !_sasPattern.hasMatch(sas)) return _invalid();

    return Success(
      PairingTranscript(
        schemaVersion: schemaVersion,
        pairingId: pairingId,
        transport: transport,
        initiatorDeviceId: initiatorDeviceId,
        initiatorPublicKey: initiatorPublicKey,
        initiatorNonce: initiatorNonce,
        responderDeviceId: responderDeviceId,
        responderPublicKey: responderPublicKey,
        responderNonce: responderNonce,
        sas: sas,
      ),
    );
  }

  static Result<PairingTranscript> _invalid() =>
      const Failure(InvalidOperation(invalidCode));

  static String? _readNonEmpty(Map<String, dynamic> json, String key) {
    final value = json[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  static List<int>? _readFixedBytes(
    Map<String, dynamic> json,
    String key,
    int length,
  ) {
    final value = _readNonEmpty(json, key);
    if (value == null) return null;
    try {
      final bytes = base64Decode(value);
      return bytes.length == length ? bytes : null;
    } on FormatException {
      return null;
    }
  }
}
