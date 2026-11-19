/// Clave estable de un hash `.22000`.
///
/// La misma línea capturada en dos equipos debe producir la misma clave para
/// poder fusionar resultados importados con los propios. Se normaliza el texto
/// (trim + minúsculas) y se calcula SHA-256 con la implementación pura del
/// módulo; no se agrega `package:crypto` en este paso.
library;

import 'dart:convert';

import 'package:dry_devil/modules/sharing/domain/sha256.dart';

/// Normaliza una línea `.22000` antes de calcular su clave.
String normalizeHashLine(String rawLine) => rawLine.trim().toLowerCase();

/// Devuelve `sha256(normalizeHashLine(rawLine))` en hex minúsculas.
String hashKey(String rawLine) =>
    sha256Hex(utf8.encode(normalizeHashLine(rawLine)));
