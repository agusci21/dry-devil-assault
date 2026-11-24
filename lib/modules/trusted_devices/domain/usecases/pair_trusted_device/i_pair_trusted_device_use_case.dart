// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/input_output/pair_trusted_device/pair_trusted_device_input.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/input_output/pair_trusted_device/pair_trusted_device_output.dart';

/// Intención del operador de vincular un equipo (Dry Devil completo o un
/// cliente con rol `client`).
///
/// No decide reglas nuevas: delega la validación de confirmaciones, código y
/// fingerprint en el intercambio de confianza.
abstract interface class IPairTrustedDeviceUseCase {
  Future<PairTrustedDeviceOutput> execute(PairTrustedDeviceInput input);
}
