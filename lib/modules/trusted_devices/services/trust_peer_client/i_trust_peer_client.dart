// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';

/// Cliente de los sobres firmados de confianza hacia un par.
///
/// Mueve `ping`/`pong` y `unpair` por el transporte elegido. No decide el
/// flujo de negocio ni verifica firmas: eso queda en el dominio. Devuelve
/// fallos tipados, nunca excepciones de control de flujo.
///
/// Todavía no existe implementación HTTP/BT; el engine acepta el contrato para
/// que la composición no cambie cuando se sume el transporte.
abstract interface class ITrustPeerClient {
  /// Envía [ping] a [endpoint] y devuelve el `pong` firmado del par.
  Future<Result<TrustPongPayload>> sendPing({
    required TrustedEndpoint endpoint,
    required TrustPingPayload ping,
  });

  /// Envía [unpair] a [endpoint] y devuelve si el par acusó recibo.
  Future<Result<bool>> sendUnpair({
    required TrustedEndpoint endpoint,
    required TrustUnpairPayload unpair,
  });
}
