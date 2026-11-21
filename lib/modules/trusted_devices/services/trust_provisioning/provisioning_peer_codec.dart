// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_provisioning_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';

/// Rutas y decodificación compartidas por los clientes HTTP/Bluetooth del
/// aprovisionamiento.
///
/// No firma, no cifra y no decide el flujo: solo prepara los cuerpos wire y
/// traduce la respuesta remota a [ProvisioningPeerStatus].
abstract final class ProvisioningPeerCodec {
  /// Ruta pública que recibe el pedido firmado.
  static const String requestPath = '/trust/provisioning/request';

  /// Ruta pública que consulta el estado de un pedido.
  static const String remoteStatusPath = '/trust/provisioning/remote-status';

  /// Sobre firmado del pedido, en JSON canónico.
  static List<int> encodeRequest(TrustProvisioningRequestPayload request) =>
      TrustSignedCodec.encode(request.toMap());

  /// Cuerpo `{provisioning_id}` de la consulta de estado.
  static List<int> encodeStatusRequest(String provisioningId) => utf8.encode(
    jsonEncode(<String, dynamic>{'provisioning_id': provisioningId}),
  );

  /// Parsea `{status: 'pending'}` o
  /// `{status: 'ready', response: {...}}`; `null` si la forma es inválida.
  static ProvisioningPeerStatus? decodeStatus(Map<String, dynamic>? json) {
    if (json == null) return null;
    final status = json['status'];
    if (status == 'pending') {
      return json['response'] == null
          ? const ProvisioningPeerStatus.pending()
          : null;
    }
    if (status != 'ready') return null;

    final map = _asStringMap(json['response']);
    if (map == null) return null;
    final response = TrustProvisioningResponsePayload.fromMap(map);
    return response == null ? null : ProvisioningPeerStatus.responded(response);
  }

  static Map<String, dynamic>? _asStringMap(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is! Map) return null;
    final map = <String, dynamic>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      if (key is! String) return null;
      map[key] = entry.value;
    }
    return map;
  }
}
