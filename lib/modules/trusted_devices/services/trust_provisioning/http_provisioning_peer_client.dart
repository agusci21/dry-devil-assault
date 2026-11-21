// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_response.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_provisioning_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_trust_provisioning_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/provisioning_peer_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// [IProvisioningPeerClient] sobre HTTP/JSON.
///
/// Mueve el pedido firmado y consulta el estado remoto. No firma, no verifica
/// ni cifra: eso vive en el servicio de dominio. No loguea cuerpos.
final class HttpProvisioningPeerClient implements IProvisioningPeerClient {
  HttpProvisioningPeerClient({TrustHttpApi? api})
    : _api = api ?? const TrustHttpApi();

  /// Código estable para endpoints cuyo transporte no es HTTP.
  static const String unsupportedCode = 'trust_transport_unsupported';

  final TrustHttpApi _api;

  @override
  Future<Result<void>> sendRequest({
    required TrustedEndpoint endpoint,
    required TrustProvisioningRequestPayload request,
  }) async {
    final uri = _uri(endpoint, ProvisioningPeerCodec.requestPath);
    if (uri is Failure<Uri>) return Failure<void>(uri.error);

    final response = await _api.postRaw(
      (uri as Success<Uri>).value,
      ProvisioningPeerCodec.encodeRequest(request),
    );
    return _asVoid(response);
  }

  @override
  Future<Result<ProvisioningPeerStatus>> fetchStatus({
    required TrustedEndpoint endpoint,
    required String provisioningId,
  }) async {
    final uri = _uri(endpoint, ProvisioningPeerCodec.remoteStatusPath);
    if (uri is Failure<Uri>) {
      return Failure<ProvisioningPeerStatus>(uri.error);
    }

    final response = await _api.postRaw(
      (uri as Success<Uri>).value,
      ProvisioningPeerCodec.encodeStatusRequest(provisioningId),
    );
    if (response is Failure<TrustHttpResponse>) {
      return Failure<ProvisioningPeerStatus>(response.error);
    }

    final status = ProvisioningPeerCodec.decodeStatus(
      (response as Success<TrustHttpResponse>).value.json,
    );
    if (status == null) {
      return const Failure<ProvisioningPeerStatus>(
        InvalidOperation(TrustProvisioningErrorCodes.invalid),
      );
    }
    return Success(status);
  }

  static Result<void> _asVoid(Result<TrustHttpResponse> response) =>
      switch (response) {
        Failure<TrustHttpResponse>(:final error) => Failure<void>(error),
        Success<TrustHttpResponse>() => const Success<void>(null),
      };

  static Result<Uri> _uri(TrustedEndpoint endpoint, String path) {
    if (endpoint.transport != PairingTransport.http) {
      return const Failure<Uri>(CouldNotExecute(unsupportedCode));
    }
    final host = endpoint.host.trim();
    final port = endpoint.port;
    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      return const Failure<Uri>(InvalidOperation(TrustedEndpoint.invalidCode));
    }
    return Success(Uri(scheme: 'http', host: host, port: port, path: path));
  }
}
