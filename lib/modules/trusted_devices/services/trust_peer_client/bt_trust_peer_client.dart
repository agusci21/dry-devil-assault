// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/i_bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';

/// [ITrustPeerClient] sobre el canal Bluetooth de confianza.
///
/// Mueve los sobres firmados `ping`/`pong` y `unpair` al MAC del endpoint por
/// RFCOMM. No firma ni verifica: eso queda en el dominio.
final class BtTrustPeerClient implements ITrustPeerClient {
  BtTrustPeerClient({required IBtTrustChannel channel}) : _channel = channel;

  /// Código estable para endpoints cuyo transporte no es Bluetooth.
  static const String unsupportedCode = 'trust_transport_unsupported';

  static const String _pongInvalid = 'trusted_pong_invalid';
  static const String _unpairRejected = 'trusted_unpair_rejected';

  static const String _pingPath = '/trust/ping';
  static const String _unpairPath = '/trust/unpair';

  final IBtTrustChannel _channel;

  @override
  Future<Result<TrustPongPayload>> sendPing({
    required TrustedEndpoint endpoint,
    required TrustPingPayload ping,
  }) async {
    if (endpoint.transport != PairingTransport.bt) {
      return const Failure<TrustPongPayload>(CouldNotExecute(unsupportedCode));
    }

    final response = await _channel.post(
      mac: endpoint.host,
      path: _pingPath,
      body: TrustSignedCodec.encode(ping.toMap()),
    );
    if (response is Failure<BtTrustResponse>) {
      return Failure<TrustPongPayload>(response.error);
    }

    final json = (response as Success<BtTrustResponse>).value.json;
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
    if (endpoint.transport != PairingTransport.bt) {
      return const Failure<bool>(CouldNotExecute(unsupportedCode));
    }

    final response = await _channel.post(
      mac: endpoint.host,
      path: _unpairPath,
      body: TrustSignedCodec.encode(unpair.toMap()),
    );
    if (response is Failure<BtTrustResponse>) {
      return Failure<bool>(response.error);
    }

    final json = (response as Success<BtTrustResponse>).value.json;
    if (json == null || json['ok'] != true) {
      return const Failure<bool>(InvalidOperation(_unpairRejected));
    }
    return const Success(true);
  }
}
