// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/i_trust_exchange.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/input_output/exchange_trust_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_exchange/input_output/exchange_trust_output.dart';

/// Intercambio de confianza sin criptografía ni I/O.
///
/// Es un seam para la UI: valida la entrada del operador y devuelve un
/// [TrustedDevice] efímero. El pareo real (intercambio de claves, verificación
/// mutua y persistencia) queda para un servicio posterior.
final class PreviewTrustExchangeService implements ITrustExchange {
  const PreviewTrustExchangeService();

  static final RegExp _codePattern = RegExp(r'^\d{6}$');
  static final RegExp _fingerprintPattern = RegExp(r'^[0-9a-fA-F]{64}$');

  static const String _fallbackLabel = 'Dispositivo de confianza';

  @override
  Future<ExchangeTrustOutput> exchange(ExchangeTrustInput input) async {
    if (!input.localConfirmed || !input.remoteConfirmed) {
      return const ExchangeTrustFailed(
        InvalidOperation('trust_confirmation_required'),
      );
    }
    if (!_codePattern.hasMatch(input.code)) {
      return const ExchangeTrustFailed(InvalidOperation('trust_invalid_code'));
    }
    if (!_fingerprintPattern.hasMatch(input.fingerprint)) {
      return const ExchangeTrustFailed(
        InvalidOperation('trust_invalid_fingerprint'),
      );
    }

    try {
      final now = DateTime.now().toUtc();
      final fingerprint = input.fingerprint;
      final label = input.label.trim();
      return ExchangeTrustSuccess(
        device: TrustedDevice(
          id: 'trusted-${now.microsecondsSinceEpoch}',
          deviceId: 'dd-${fingerprint.substring(0, 12).toLowerCase()}',
          label: label.isEmpty ? _fallbackLabel : label,
          fingerprint: fingerprint,
          transport: input.transport,
          pairedAt: now,
          lastSeenAt: now,
        ),
      );
    } catch (_) {
      return const ExchangeTrustFailed(
        UnexpectedError('trust_exchange_failed'),
      );
    }
  }
}
