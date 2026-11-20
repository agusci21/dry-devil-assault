// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';

/// Transporte de los sobres de pareo.
///
/// Solo mueve bytes entre dos endpoints: no decide reglas de negocio ni
/// verifica firmas. Esa responsabilidad queda en la state machine, que además
/// es la única que posee el transcript completo. Cada adaptador (HTTP, BT) es
/// una implementación de esta interfaz.
abstract interface class IPairingTransport {
  /// Envía [request] a [endpoint] y devuelve la aceptación del peer.
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  });

  /// Envía [confirm] y devuelve:
  /// - `null` si el peer todavía no confirmó (queda pendiente),
  /// - la confirmación firmada del peer si ya la emitió,
  /// - `Failure` si el transporte falló.
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  });
}
