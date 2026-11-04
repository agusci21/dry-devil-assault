import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_envelope.dart';

/// Codec NDJSON del protocolo de control (v1).
///
/// Una línea es un objeto JSON plano. [encode] siempre agrega el `\n` de
/// framing; [decodeLine] y [decodeObject] nunca lanzan: todo fallo esperado se
/// devuelve como `Failure` con un `AppError` estable.
final class NdjsonCodec {
  const NdjsonCodec();

  /// Serializa [envelope] como una línea NDJSON terminada en `\n`.
  String encode(ControlEnvelope envelope) {
    return '${jsonEncode(envelope.toJson())}\n';
  }

  /// Decodifica una línea y valida el sobre del protocolo.
  ///
  /// Errores: `empty_line` (línea vacía), `invalid_json` (JSON roto),
  /// `invalid_message` (no es objeto o falta/malforma `id`/`type`) y
  /// `unsupported_protocol` (`v` presente y distinto de `1`).
  Result<ControlEnvelope> decodeLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      return const Failure(InvalidOperation('empty_line'));
    }

    final objectResult = decodeObject(trimmed);
    if (objectResult is Failure<Map<String, dynamic>>) {
      return Failure(objectResult.error);
    }
    final json = (objectResult as Success<Map<String, dynamic>>).value;

    final id = json['id'];
    final type = json['type'];
    if (id is! String || type is! String) {
      return const Failure(InvalidOperation('invalid_message'));
    }

    final rawVersion = json['v'];
    if (rawVersion != null && rawVersion != 1) {
      return const Failure(InvalidOperation('unsupported_protocol'));
    }

    return Success(ControlEnvelope.fromJson(json));
  }

  /// Decodifica una línea como objeto JSON plano, sin validar el sobre.
  ///
  /// Lo usan los transportes que necesitan inspeccionar el mensaje antes de
  /// construir el [ControlEnvelope] (por ejemplo, para elegir un handler por
  /// `type`). Devuelve `empty_line`, `invalid_json` o `invalid_message` con la
  /// misma semántica que [decodeLine].
  Result<Map<String, dynamic>> decodeObject(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      return const Failure(InvalidOperation('empty_line'));
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      return const Failure(InvalidOperation('invalid_json'));
    }
    if (decoded is! Map) {
      return const Failure(InvalidOperation('invalid_message'));
    }
    return Success(Map<String, dynamic>.from(decoded));
  }
}
