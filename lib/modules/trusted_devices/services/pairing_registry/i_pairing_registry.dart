// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';

/// State machine en memoria del pareo mutuo.
///
/// El registro es la única pieza que posee el transcript completo y decide las
/// transiciones. Los transportes solo mueven sobres; la UI, el catálogo y la
/// TUI consumen [PairingSessionView] y nunca ven claves ni nonces.
abstract interface class IPairingRegistry {
  /// Inicia un pareo como iniciador y espera la aceptación firmada.
  Future<PairingSessionOutput> start(StartPairingInput input);

  /// Acepta una solicitud entrante como respondedor.
  Future<ReceivePairingRequestOutput> receiveRequest(
    ReceivePairingRequestInput input,
  );

  /// Confirma localmente el SAS mostrado al operador.
  Future<PairingSessionOutput> localConfirm(LocalConfirmPairingInput input);

  /// Procesa la confirmación firmada del peer.
  Future<PairingConfirmOutput> receiveConfirm(ReceivePairingConfirmInput input);

  /// Reconsulta el peer para completar una confirmación pendiente.
  Future<PairingSessionOutput> refresh(PairingIdInput input);

  /// Rechaza la sesión de forma explícita.
  Future<PairingSessionOutput> reject(PairingIdInput input);

  /// Cancela la sesión de forma explícita.
  Future<PairingSessionOutput> cancel(PairingIdInput input);

  /// Devuelve el estado actual de una sesión, expirándola si corresponde.
  Future<PairingSessionOutput> status(PairingIdInput input);

  /// Lista las sesiones no terminales, ordenadas por creación.
  Future<PendingPairingsOutput> pending(ListPendingPairingInput input);
}
