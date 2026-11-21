// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/i_bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';

/// [IPairingTransport] sobre el canal Bluetooth de confianza.
///
/// Envía los sobres de pareo al MAC del endpoint por RFCOMM y devuelve lo que
/// el peer respondió. Como el transporte HTTP, solo mueve bytes: la state
/// machine es la única que firma, verifica y decide.
final class BtPairingTransport implements IPairingTransport {
  BtPairingTransport({required IBtTrustChannel channel}) : _channel = channel;

  /// Código estable para endpoints cuyo transporte no es Bluetooth.
  static const String unsupportedCode = 'pairing_transport_unsupported';

  static const String _invalidPayload = 'pairing_payload_invalid';

  static const String _requestPath = '/trust/pairing/request';
  static const String _confirmPath = '/trust/pairing/confirm';

  final IBtTrustChannel _channel;

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) async {
    if (endpoint.transport != PairingTransport.bt) {
      return const Failure<PairingAcceptPayload>(
        CouldNotExecute(unsupportedCode),
      );
    }

    final response = await _channel.post(
      mac: endpoint.host,
      path: _requestPath,
      body: PairingPayloadCodec.encodeRequest(request),
    );
    if (response is Failure<BtTrustResponse>) {
      return Failure<PairingAcceptPayload>(response.error);
    }

    // Los bytes de la aceptación se validan tal cual llegaron por el wire.
    return PairingPayloadCodec.decodeAccept(
      (response as Success<BtTrustResponse>).value.bodyBytes,
    );
  }

  @override
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  }) async {
    if (endpoint.transport != PairingTransport.bt) {
      return const Failure<PairingConfirmPayload?>(
        CouldNotExecute(unsupportedCode),
      );
    }

    final response = await _channel.post(
      mac: endpoint.host,
      path: _confirmPath,
      body: PairingPayloadCodec.encodeConfirm(confirm),
    );
    if (response is Failure<BtTrustResponse>) {
      // Un 409 `pairing_rejected`/`pairing_cancelled`/`pairing_expired` llega
      // con su código exacto desde el canal; la state machine lo usa.
      return Failure<PairingConfirmPayload?>(response.error);
    }

    return _decodeLocalConfirm((response as Success<BtTrustResponse>).value);
  }

  Result<PairingConfirmPayload?> _decodeLocalConfirm(BtTrustResponse response) {
    final raw = response.json?['local_confirm'];
    if (raw == null) return const Success<PairingConfirmPayload?>(null);
    if (raw is! String || raw.isEmpty) {
      return const Failure<PairingConfirmPayload?>(
        InvalidOperation(_invalidPayload),
      );
    }

    final List<int> bytes;
    try {
      bytes = base64Decode(raw);
    } on FormatException {
      return const Failure<PairingConfirmPayload?>(
        InvalidOperation(_invalidPayload),
      );
    }

    return switch (PairingPayloadCodec.decodeConfirm(bytes)) {
      Success<PairingConfirmPayload>(:final value) =>
        Success<PairingConfirmPayload?>(value),
      Failure<PairingConfirmPayload>(:final error) =>
        Failure<PairingConfirmPayload?>(error),
    };
  }
}
