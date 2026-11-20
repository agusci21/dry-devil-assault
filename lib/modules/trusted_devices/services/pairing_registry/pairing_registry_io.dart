// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';

/// Entrada de `IPairingRegistry.start`.
///
/// [endpoint] es el destino del request; [localEndpoints] son las direcciones
/// por las que el peer puede devolver la aceptación.
final class StartPairingInput {
  StartPairingInput({
    required this.endpoint,
    required List<TrustedEndpoint> localEndpoints,
    this.peerName,
  }) : localEndpoints = List<TrustedEndpoint>.unmodifiable(localEndpoints);

  final TrustedEndpoint endpoint;
  final List<TrustedEndpoint> localEndpoints;

  /// Nombre sugerido del peer, solo informativo para la UI.
  final String? peerName;
}

/// Entrada de `IPairingRegistry.receiveRequest`.
///
/// [rawBytes] son los bytes wire exactos recibidos: su SHA-256 ata la
/// aceptación al request firmado.
final class ReceivePairingRequestInput {
  ReceivePairingRequestInput({
    required this.payload,
    required List<int> rawBytes,
    required List<TrustedEndpoint> responderEndpoints,
  }) : rawBytes = List<int>.unmodifiable(rawBytes),
       responderEndpoints = List<TrustedEndpoint>.unmodifiable(
         responderEndpoints,
       );

  final PairingRequestPayload payload;
  final List<int> rawBytes;
  final List<TrustedEndpoint> responderEndpoints;
}

/// Entrada de `IPairingRegistry.localConfirm`.
final class LocalConfirmPairingInput {
  const LocalConfirmPairingInput({required this.pairingId, this.sas});

  final String pairingId;

  /// SAS que el operador vio en pantalla; debe coincidir con el de la sesión.
  final String? sas;
}

/// Entrada de las operaciones que solo necesitan el identificador.
final class PairingIdInput {
  const PairingIdInput({required this.pairingId});

  final String pairingId;
}

/// Entrada de `IPairingRegistry.receiveConfirm`.
final class ReceivePairingConfirmInput {
  ReceivePairingConfirmInput({required this.payload});

  final PairingConfirmPayload payload;
}

/// Entrada de `IPairingRegistry.pending`; sin parámetros.
final class ListPendingPairingInput {
  const ListPendingPairingInput();
}

/// Resultado de `start`, `localConfirm`, `refresh`, `reject`, `cancel` y
/// `status`.
sealed class PairingSessionOutput {
  const PairingSessionOutput();
}

final class PairingSessionSuccess extends PairingSessionOutput {
  const PairingSessionSuccess({required this.view});

  final PairingSessionView view;
}

final class PairingSessionFailed extends PairingSessionOutput {
  const PairingSessionFailed(this.error);

  final AppError error;
}

/// Resultado de `receiveRequest`: la aceptación a devolver y la vista local.
sealed class ReceivePairingRequestOutput {
  const ReceivePairingRequestOutput();
}

final class ReceivePairingRequestSuccess extends ReceivePairingRequestOutput {
  const ReceivePairingRequestSuccess({
    required this.accept,
    required this.view,
  });

  final PairingAcceptPayload accept;
  final PairingSessionView view;
}

final class ReceivePairingRequestFailed extends ReceivePairingRequestOutput {
  const ReceivePairingRequestFailed(this.error);

  final AppError error;
}

/// Resultado de `receiveConfirm`.
sealed class PairingConfirmOutput {
  const PairingConfirmOutput();
}

final class PairingConfirmSuccess extends PairingConfirmOutput {
  const PairingConfirmSuccess({
    required this.view,
    required this.localConfirmPayload,
  });

  final PairingSessionView view;

  /// Confirmación propia a enviar al peer, o `null` si no corresponde.
  final PairingConfirmPayload? localConfirmPayload;
}

final class PairingConfirmFailed extends PairingConfirmOutput {
  const PairingConfirmFailed(this.error);

  final AppError error;
}

/// Resultado de `pending`.
sealed class PendingPairingsOutput {
  const PendingPairingsOutput();
}

final class PendingPairingsSuccess extends PendingPairingsOutput {
  PendingPairingsSuccess({required List<PairingSessionView> sessions})
    : sessions = List<PairingSessionView>.unmodifiable(sessions);

  final List<PairingSessionView> sessions;
}

final class PendingPairingsFailed extends PendingPairingsOutput {
  const PendingPairingsFailed(this.error);

  final AppError error;
}
