// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:collection';
import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';

/// JSON canónico de los sobres de confianza (`ping`/`pong`/`unpair`).
///
/// [encode] produce bytes deterministas: claves ordenadas recursivamente con
/// `SplayTreeMap`, listas en orden y sin espacios. [signingBytes] devuelve
/// `utf8(domain) + 0x0A + JSON canónico sin firma`, que es exactamente lo que
/// se firma con Ed25519.
///
/// No contiene criptografía: solo serialización y decodificación.
abstract final class TrustSignedCodec {
  /// Código estable de error para cualquier sobre malformado.
  static const String invalidCode = 'trust_payload_invalid';

  static const int _separator = 0x0A;

  /// Serializa [map] a JSON canónico UTF-8.
  ///
  /// La firma no se agrega ni se quita: el llamador decide qué mapa canonicalizar
  /// (`toUnsignedMap` para firmar, `toMap` para el wire).
  static List<int> encode(Map<String, dynamic> map) =>
      utf8.encode(jsonEncode(_canonicalize(map)));

  /// Mensaje firmado: dominio + `0x0A` + JSON canónico de [unsignedMap].
  static List<int> signingBytes(
    TrustOperationDomain domain,
    Map<String, dynamic> unsignedMap,
  ) => <int>[
    ...utf8.encode(domain.wireName),
    _separator,
    ...encode(unsignedMap),
  ];

  /// Decodifica [bytes] como objeto JSON.
  ///
  /// Devuelve [Failure] con [invalidCode] si los bytes no son UTF-8 válido, si
  /// el JSON es inválido o si la raíz no es un objeto.
  static Result<Map<String, dynamic>> decode(List<int> bytes) {
    final String source;
    try {
      source = utf8.decode(bytes);
    } on FormatException {
      return _invalid();
    }

    final Object? parsed;
    try {
      parsed = jsonDecode(source);
    } on FormatException {
      return _invalid();
    }
    if (parsed is! Map<String, dynamic>) return _invalid();
    return Success<Map<String, dynamic>>(parsed);
  }

  static Result<Map<String, dynamic>> _invalid() =>
      Failure<Map<String, dynamic>>(const InvalidOperation(invalidCode));

  static Object? _canonicalize(Object? value) {
    if (value is Map) {
      final sorted = SplayTreeMap<String, Object?>();
      for (final entry in value.entries) {
        final key = entry.key;
        sorted[key is String ? key : key.toString()] = _canonicalize(
          entry.value,
        );
      }
      return sorted;
    }
    if (value is List) {
      return value.map(_canonicalize).toList(growable: false);
    }
    return value;
  }
}
