// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';

/// Resultado de `ITrustedIdentityService.ensureIdentity`.
///
/// Solo expone la parte pública: la clave privada nunca sale del servicio.
sealed class EnsureIdentityOutput {
  const EnsureIdentityOutput();
}

final class EnsureIdentitySuccess extends EnsureIdentityOutput {
  const EnsureIdentitySuccess({required this.identity});

  final PublicIdentity identity;
}

final class EnsureIdentityFailed extends EnsureIdentityOutput {
  const EnsureIdentityFailed(this.error);

  final AppError error;
}
