// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';

/// [ITrustPeerClient] que despacha según el transporte del endpoint.
///
/// Mantiene un cliente por transporte (HTTP, Bluetooth) para que el engine
/// siga hablando un único contrato. Sin adaptador devuelve un fallo tipado.
final class TrustPeerClientRouter implements ITrustPeerClient {
  TrustPeerClientRouter({
    required ITrustPeerClient http,
    required ITrustPeerClient bt,
  }) : _http = http,
       _bt = bt;

  /// Código estable para endpoints sin adaptador de transporte.
  static const String unsupportedCode = 'trust_transport_unsupported';

  final ITrustPeerClient _http;
  final ITrustPeerClient _bt;

  @override
  Future<Result<TrustPongPayload>> sendPing({
    required TrustedEndpoint endpoint,
    required TrustPingPayload ping,
  }) {
    final client = _select(endpoint.transport);
    if (client == null) {
      return Future.value(
        const Failure<TrustPongPayload>(CouldNotExecute(unsupportedCode)),
      );
    }
    return client.sendPing(endpoint: endpoint, ping: ping);
  }

  @override
  Future<Result<bool>> sendUnpair({
    required TrustedEndpoint endpoint,
    required TrustUnpairPayload unpair,
  }) {
    final client = _select(endpoint.transport);
    if (client == null) {
      return Future.value(
        const Failure<bool>(CouldNotExecute(unsupportedCode)),
      );
    }
    return client.sendUnpair(endpoint: endpoint, unpair: unpair);
  }

  ITrustPeerClient? _select(PairingTransport transport) => switch (transport) {
    PairingTransport.http => _http,
    PairingTransport.bt => _bt,
  };
}
