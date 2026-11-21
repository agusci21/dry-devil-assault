// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/i_bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_provisioning_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_trust_provisioning_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/provisioning_peer_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// [IProvisioningPeerClient] sobre el canal Bluetooth de confianza.
///
/// Envía el pedido firmado al MAC del endpoint por RFCOMM. No firma, no
/// verifica, no cifra y no loguea cuerpos.
final class BtProvisioningPeerClient implements IProvisioningPeerClient {
  BtProvisioningPeerClient({required IBtTrustChannel channel})
    : _channel = channel;

  /// Código estable para endpoints cuyo transporte no es Bluetooth.
  static const String unsupportedCode = 'trust_transport_unsupported';

  final IBtTrustChannel _channel;

  @override
  Future<Result<void>> sendRequest({
    required TrustedEndpoint endpoint,
    required TrustProvisioningRequestPayload request,
  }) async {
    if (endpoint.transport != PairingTransport.bt) {
      return const Failure<void>(CouldNotExecute(unsupportedCode));
    }
    final response = await _channel.post(
      mac: endpoint.host,
      path: ProvisioningPeerCodec.requestPath,
      body: ProvisioningPeerCodec.encodeRequest(request),
    );
    return switch (response) {
      Failure<BtTrustResponse>(:final error) => Failure<void>(error),
      Success<BtTrustResponse>() => const Success<void>(null),
    };
  }

  @override
  Future<Result<ProvisioningPeerStatus>> fetchStatus({
    required TrustedEndpoint endpoint,
    required String provisioningId,
  }) async {
    if (endpoint.transport != PairingTransport.bt) {
      return const Failure<ProvisioningPeerStatus>(
        CouldNotExecute(unsupportedCode),
      );
    }
    final response = await _channel.post(
      mac: endpoint.host,
      path: ProvisioningPeerCodec.remoteStatusPath,
      body: ProvisioningPeerCodec.encodeStatusRequest(provisioningId),
    );
    if (response is Failure<BtTrustResponse>) {
      return Failure<ProvisioningPeerStatus>(response.error);
    }

    final status = ProvisioningPeerCodec.decodeStatus(
      (response as Success<BtTrustResponse>).value.json,
    );
    if (status == null) {
      return const Failure<ProvisioningPeerStatus>(
        InvalidOperation(TrustProvisioningErrorCodes.invalid),
      );
    }
    return Success(status);
  }
}
