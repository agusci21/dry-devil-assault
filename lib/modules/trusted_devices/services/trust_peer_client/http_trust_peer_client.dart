// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_response.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';

/// [ITrustPeerClient] sobre HTTP/JSON.
///
/// Mueve los sobres firmados `ping`/`pong` y `unpair`. No firma ni verifica:
/// eso queda en el dominio. El adaptador Bluetooth se implementa aparte.
final class HttpTrustPeerClient implements ITrustPeerClient {
  HttpTrustPeerClient({TrustHttpApi? api}) : _api = api ?? const TrustHttpApi();

  /// Código estable para endpoints cuyo transporte todavía no existe.
  static const String unsupportedCode = 'trust_transport_unsupported';

  static const String _pongInvalid = 'trusted_pong_invalid';
  static const String _unpairRejected = 'trusted_unpair_rejected';

  final TrustHttpApi _api;

  @override
  Future<Result<TrustPongPayload>> sendPing({
    required TrustedEndpoint endpoint,
    required TrustPingPayload ping,
  }) async {
    final uri = _uri(endpoint, const ['trust', 'ping']);
    if (uri is Failure<Uri>) {
      return Failure<TrustPongPayload>(uri.error);
    }

    final response = await _api.postRaw(
      (uri as Success<Uri>).value,
      TrustSignedCodec.encode(ping.toMap()),
    );
    if (response is Failure<TrustHttpResponse>) {
      return Failure<TrustPongPayload>(response.error);
    }

    final json = (response as Success<TrustHttpResponse>).value.json;
    final pong = json == null ? null : TrustPongPayload.fromMap(json);
    if (pong == null) {
      return const Failure<TrustPongPayload>(InvalidOperation(_pongInvalid));
    }
    return Success(pong);
  }

  @override
  Future<Result<bool>> sendUnpair({
    required TrustedEndpoint endpoint,
    required TrustUnpairPayload unpair,
  }) async {
    final uri = _uri(endpoint, const ['trust', 'unpair']);
    if (uri is Failure<Uri>) {
      return Failure<bool>(uri.error);
    }

    final response = await _api.postRaw(
      (uri as Success<Uri>).value,
      TrustSignedCodec.encode(unpair.toMap()),
    );
    if (response is Failure<TrustHttpResponse>) {
      return Failure<bool>(response.error);
    }

    final json = (response as Success<TrustHttpResponse>).value.json;
    if (json == null || json['ok'] != true) {
      return const Failure<bool>(InvalidOperation(_unpairRejected));
    }
    return const Success(true);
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
