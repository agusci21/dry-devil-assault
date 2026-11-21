// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_channel.dart';

/// Canal Bluetooth de confianza.
///
/// Mueve un `POST` crudo al MAC del par por RFCOMM y devuelve la respuesta
/// HTTP tal cual llegó. No conoce el protocolo de confianza ni decide reglas
/// de negocio: solo transporte de bytes.
abstract interface class IBtTrustChannel {
  /// Envía un `POST <path>` con [body] al par [mac].
  Future<Result<BtTrustResponse>> post({
    required String mac,
    required String path,
    required List<int> body,
  });
}
