// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';

/// [IPairingTransport] que despacha según el transporte del endpoint.
///
/// Mantiene un adaptador por transporte (HTTP, Bluetooth) y deja que la state
/// machine siga hablando un único contrato. Un endpoint sin adaptador devuelve
/// un fallo tipado, nunca una excepción.
final class PairingTransportRouter implements IPairingTransport {
  PairingTransportRouter({
    required IPairingTransport http,
    required IPairingTransport bt,
  }) : _http = http,
       _bt = bt;

  /// Código estable para endpoints sin adaptador de transporte.
  static const String unsupportedCode = 'pairing_transport_unsupported';

  final IPairingTransport _http;
  final IPairingTransport _bt;

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) {
    final transport = _select(endpoint.transport);
    if (transport == null) {
      return Future.value(
        const Failure<PairingAcceptPayload>(CouldNotExecute(unsupportedCode)),
      );
    }
    return transport.sendRequest(request: request, endpoint: endpoint);
  }

  @override
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  }) {
    final transport = _select(endpoint.transport);
    if (transport == null) {
      return Future.value(
        const Failure<PairingConfirmPayload?>(CouldNotExecute(unsupportedCode)),
      );
    }
    return transport.sendConfirm(confirm: confirm, endpoint: endpoint);
  }

  IPairingTransport? _select(PairingTransport transport) => switch (transport) {
    PairingTransport.http => _http,
    PairingTransport.bt => _bt,
  };
}
