// SPDX-License-Identifier: AGPL-3.0-or-later

/// Respuesta cruda de una llamada al servidor de confianza.
///
/// [bodyBytes] conserva los bytes exactos (los sobres firmados se validan sobre
/// el wire, no sobre una re-serialización). [json] es el cuerpo parseado cuando
/// era un objeto JSON; `null` si el cuerpo venía vacío.
final class TrustHttpResponse {
  const TrustHttpResponse({
    required this.statusCode,
    required this.bodyBytes,
    this.json,
  });

  final int statusCode;
  final List<int> bodyBytes;
  final Map<String, dynamic>? json;
}
