// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/i_pair_trusted_device_use_case.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/input_output/pair_trusted_device/pair_trusted_device_input.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/pair_trusted_device/input_output/pair_trusted_device/pair_trusted_device_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/i_trust_exchange.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/input_output/exchange_trust_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/input_output/exchange_trust_output.dart';

/// `IPairTrustedDeviceUseCase` implementation.
///
/// Orquesta el intercambio de confianza y traduce su resultado al contrato del
/// caso de uso. Las reglas (confirmaciones, código, fingerprint) viven en el
/// servicio; acá no se duplican ni se agregan.
final class PairTrustedDeviceUseCase implements IPairTrustedDeviceUseCase {
  PairTrustedDeviceUseCase({required ITrustExchange exchange})
    : _exchange = exchange;

  final ITrustExchange _exchange;

  @override
  Future<PairTrustedDeviceOutput> execute(PairTrustedDeviceInput input) async {
    final output = await _exchange.exchange(
      ExchangeTrustInput(
        transport: input.transport,
        label: input.label,
        code: input.code,
        fingerprint: input.fingerprint,
        localConfirmed: input.localConfirmed,
        remoteConfirmed: input.remoteConfirmed,
      ),
    );
    return switch (output) {
      ExchangeTrustSuccess(:final device) => PairTrustedDeviceSuccess(
        device: device,
      ),
      ExchangeTrustFailed(:final error) => PairTrustedDeviceFailed(error),
    };
  }
}
