// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_provisioning_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// [IProvisioningPeerClient] que despacha según el transporte del endpoint.
///
/// Mantiene un cliente por transporte (HTTP, Bluetooth) para que el servicio de
/// dominio siga hablando un único contrato. Sin adaptador devuelve un fallo
/// tipado.
final class ProvisioningPeerClientRouter implements IProvisioningPeerClient {
  ProvisioningPeerClientRouter({
    required IProvisioningPeerClient http,
    required IProvisioningPeerClient bt,
  }) : _http = http,
       _bt = bt;

  /// Código estable para endpoints sin adaptador de transporte.
  static const String unsupportedCode = 'trust_transport_unsupported';

  final IProvisioningPeerClient _http;
  final IProvisioningPeerClient _bt;

  @override
  Future<Result<void>> sendRequest({
    required TrustedEndpoint endpoint,
    required TrustProvisioningRequestPayload request,
  }) {
    final client = _select(endpoint.transport);
    if (client == null) {
      return Future.value(
        const Failure<void>(CouldNotExecute(unsupportedCode)),
      );
    }
    return client.sendRequest(endpoint: endpoint, request: request);
  }

  @override
  Future<Result<ProvisioningPeerStatus>> fetchStatus({
    required TrustedEndpoint endpoint,
    required String provisioningId,
  }) {
    final client = _select(endpoint.transport);
    if (client == null) {
      return Future.value(
        const Failure<ProvisioningPeerStatus>(CouldNotExecute(unsupportedCode)),
      );
    }
    return client.fetchStatus(
      endpoint: endpoint,
      provisioningId: provisioningId,
    );
  }

  IProvisioningPeerClient? _select(PairingTransport transport) =>
      switch (transport) {
        PairingTransport.http => _http,
        PairingTransport.bt => _bt,
      };
}
