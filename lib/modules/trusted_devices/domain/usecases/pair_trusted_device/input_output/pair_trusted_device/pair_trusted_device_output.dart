// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Resultado de `PairTrustedDevice`.
sealed class PairTrustedDeviceOutput {
  const PairTrustedDeviceOutput();
}

final class PairTrustedDeviceSuccess extends PairTrustedDeviceOutput {
  const PairTrustedDeviceSuccess({required this.device});

  final TrustedDevice device;
}

final class PairTrustedDeviceFailed extends PairTrustedDeviceOutput {
  const PairTrustedDeviceFailed(this.error);

  final AppError error;
}
