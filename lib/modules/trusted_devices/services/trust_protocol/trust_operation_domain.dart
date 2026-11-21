// SPDX-License-Identifier: AGPL-3.0-or-later

/// Dominios de firma de los sobres de confianza.
///
/// `ping`, `pong`, `unpair` y los sobres de aprovisionamiento comparten el
/// formato de sobre, pero cada uno firma con un prefijo distinto para que una
/// firma de un dominio nunca sea válida como otro (separación de dominios).
enum TrustOperationDomain {
  ping('DD-PING-v1'),
  pong('DD-PONG-v1'),
  unpair('DD-UNPAIR-v1'),
  provisioningRequest('DD-PROVISION-REQ-v1'),
  provisioningResponse('DD-PROVISION-RES-v1');

  const TrustOperationDomain(this.wireName);

  /// Prefijo estable que viaja en los bytes firmados.
  final String wireName;
}
