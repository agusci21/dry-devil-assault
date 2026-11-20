// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_response.dart';

/// [IPairingTransport] sobre HTTP/JSON.
///
/// Solo mueve los bytes del sobre: la state machine es la única que firma,
/// verifica y decide. El Bluetooth queda fuera de este adaptador y devuelve un
/// error tipado hasta que exista su implementación.
final class HttpPairingTransport implements IPairingTransport {
  HttpPairingTransport({TrustHttpApi? api})
    : _api = api ?? const TrustHttpApi();

  /// Código estable para endpoints cuyo transporte todavía no existe.
  static const String unsupportedCode = 'pairing_transport_unsupported';

  static const String _invalidPayload = 'pairing_payload_invalid';

  final TrustHttpApi _api;

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) async {
    final uri = _uri(endpoint, const ['trust', 'pairing', 'request']);
    if (uri is Failure<Uri>) {
      return Failure<PairingAcceptPayload>(uri.error);
    }

    final response = await _api.postRaw(
      (uri as Success<Uri>).value,
      PairingPayloadCodec.encodeRequest(request),
    );
    if (response is Failure<TrustHttpResponse>) {
      return Failure<PairingAcceptPayload>(response.error);
    }

    // Los bytes de la aceptación se validan tal cual llegaron por el wire.
    return PairingPayloadCodec.decodeAccept(
      (response as Success<TrustHttpResponse>).value.bodyBytes,
    );
  }

  @override
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  }) async {
    final uri = _uri(endpoint, const ['trust', 'pairing', 'confirm']);
    if (uri is Failure<Uri>) {
      return Failure<PairingConfirmPayload?>(uri.error);
    }

    final response = await _api.postRaw(
      (uri as Success<Uri>).value,
      PairingPayloadCodec.encodeConfirm(confirm),
    );
    if (response is Failure<TrustHttpResponse>) {
      // Un 409 `pairing_rejected`/`pairing_cancelled`/`pairing_expired` llega
      // con su código exacto desde [TrustHttpApi]; la state machine lo usa.
      return Failure<PairingConfirmPayload?>(response.error);
    }

    return _decodeLocalConfirm((response as Success<TrustHttpResponse>).value);
  }

  Result<PairingConfirmPayload?> _decodeLocalConfirm(
    TrustHttpResponse response,
  ) {
    final raw = response.json?['local_confirm'];
    if (raw == null) return const Success<PairingConfirmPayload?>(null);
    if (raw is! String || raw.isEmpty) {
      return const Failure<PairingConfirmPayload?>(
        InvalidOperation(_invalidPayload),
      );
    }

    final List<int> bytes;
    try {
      bytes = base64Decode(raw);
    } on FormatException {
      return const Failure<PairingConfirmPayload?>(
        InvalidOperation(_invalidPayload),
      );
    }

    return switch (PairingPayloadCodec.decodeConfirm(bytes)) {
      Success<PairingConfirmPayload>(:final value) =>
        Success<PairingConfirmPayload?>(value),
      Failure<PairingConfirmPayload>(:final error) =>
        Failure<PairingConfirmPayload?>(error),
    };
  }

  static Result<Uri> _uri(TrustedEndpoint endpoint, List<String> segments) {
    if (endpoint.transport != PairingTransport.http) {
      return const Failure<Uri>(CouldNotExecute(unsupportedCode));
    }
    final host = endpoint.host.trim();
    final port = endpoint.port;
    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      return const Failure<Uri>(InvalidOperation(TrustedEndpoint.invalidCode));
    }
    return Success(
      Uri(scheme: 'http', host: host, port: port, pathSegments: segments),
    );
  }
}
