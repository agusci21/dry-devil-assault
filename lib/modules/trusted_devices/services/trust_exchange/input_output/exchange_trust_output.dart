// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Resultado de `ITrustExchange.exchange`.
sealed class ExchangeTrustOutput {
  const ExchangeTrustOutput();
}

final class ExchangeTrustSuccess extends ExchangeTrustOutput {
  const ExchangeTrustSuccess({required this.device});

  final TrustedDevice device;
}

final class ExchangeTrustFailed extends ExchangeTrustOutput {
  const ExchangeTrustFailed(this.error);

  final AppError error;
}
