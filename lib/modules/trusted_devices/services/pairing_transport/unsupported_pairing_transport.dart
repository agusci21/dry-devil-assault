// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';

/// Implementación por defecto mientras no exista un adaptador real.
///
/// El paso de transporte HTTP/BT la sustituye en la composición; acá solo
/// devuelve un error tipado, sin tocar red ni Bluetooth.
final class UnsupportedPairingTransport implements IPairingTransport {
  const UnsupportedPairingTransport();

  /// Código estable de error de esta implementación.
  static const String unsupportedCode = 'pairing_transport_unsupported';

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) => Future<Result<PairingAcceptPayload>>.value(
    const Failure<PairingAcceptPayload>(CouldNotExecute(unsupportedCode)),
  );

  @override
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  }) => Future<Result<PairingConfirmPayload?>>.value(
    const Failure<PairingConfirmPayload?>(CouldNotExecute(unsupportedCode)),
  );
}
