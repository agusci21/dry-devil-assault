// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// Estado remoto de un pedido de aprovisionamiento.
///
/// [pending] y [response] son mutuamente excluyentes: mientras el peer no haya
/// decidido, [response] es `null`. El invariante se valida al construir.
final class ProvisioningPeerStatus extends Equatable {
  const ProvisioningPeerStatus._({required this.pending, this.response})
    : assert(
        pending == (response == null),
        'pending and response are mutually exclusive',
      );

  /// El peer todavía no emitió una respuesta.
  const ProvisioningPeerStatus.pending() : this._(pending: true);

  /// El peer ya emitió una respuesta firmada.
  const ProvisioningPeerStatus.responded(
    TrustProvisioningResponsePayload response,
  ) : this._(pending: false, response: response);

  final bool pending;
  final TrustProvisioningResponsePayload? response;

  @override
  List<Object?> get props => [pending, response];

  @override
  String toString() => pending
      ? 'ProvisioningPeerStatus(pending)'
      : 'ProvisioningPeerStatus(responded)';
}

/// Cliente del canal de aprovisionamiento hacia un peer de confianza.
///
/// Mueve el pedido firmado y consulta si el peer ya emitió una respuesta. No
/// decide el flujo de negocio, no cifra ni descifra y no verifica firmas: eso
/// vive en el servicio de dominio. Las implementaciones HTTP/BT llegan en un
/// paso posterior; este contrato existe para no cambiar la composición después.
abstract interface class IProvisioningPeerClient {
  /// Entrega [request] en [endpoint].
  ///
  /// Devuelve [Success] si el peer lo aceptó para evaluación; un fallo de
  /// transporte o de validación remota es [Failure] con [AppError] tipado.
  Future<Result<void>> sendRequest({
    required TrustedEndpoint endpoint,
    required TrustProvisioningRequestPayload request,
  });

  /// Consulta el estado de [provisioningId] en [endpoint].
  ///
  /// Devuelve [ProvisioningPeerStatus.pending] mientras el peer no respondió o
  /// [ProvisioningPeerStatus.responded] con el sobre firmado.
  Future<Result<ProvisioningPeerStatus>> fetchStatus({
    required TrustedEndpoint endpoint,
    required String provisioningId,
  });
}
