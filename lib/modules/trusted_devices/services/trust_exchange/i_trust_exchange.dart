// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/input_output/exchange_trust_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/input_output/exchange_trust_output.dart';

/// Intercambio de confianza entre dos equipos: un Dry Devil completo o un
/// cliente que declara rol `client`.
///
/// La implementación real verificará ambas confirmaciones, el código y el
/// fingerprint antes de aceptar el par. Ninguna variante lanza excepciones.
abstract interface class ITrustExchange {
  Future<ExchangeTrustOutput> exchange(ExchangeTrustInput input);
}
