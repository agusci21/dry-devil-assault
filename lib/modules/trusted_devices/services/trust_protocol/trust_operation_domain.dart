// SPDX-License-Identifier: AGPL-3.0-or-later

/// Dominios de firma de los sobres de confianza.
///
/// `ping`, `pong`, `unpair`, los sobres de aprovisionamiento y el handshake de
/// control comparten el formato de sobre, pero cada uno firma con un prefijo
/// distinto para que una firma de un dominio nunca sea válida como otro
/// (separación de dominios).
///
/// El handshake de control tiene dos dominios: [controlAuth] para el cliente que
/// demuestra ser un dispositivo de confianza y [controlAuthAck] para el ACK que
/// firma el servidor.
enum TrustOperationDomain {
  ping('DD-PING-v1'),
  pong('DD-PONG-v1'),
  unpair('DD-UNPAIR-v1'),
  provisioningRequest('DD-PROVISION-REQ-v1'),
  provisioningResponse('DD-PROVISION-RES-v1'),
  controlAuth('DD-CONTROL-AUTH-v1'),
  controlAuthAck('DD-CONTROL-AUTH-ACK-v1');

  const TrustOperationDomain(this.wireName);

  /// Prefijo estable que viaja en los bytes firmados.
  final String wireName;
}
