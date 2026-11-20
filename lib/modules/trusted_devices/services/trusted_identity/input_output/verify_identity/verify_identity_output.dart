// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de `ITrustedIdentityService.verify`.
sealed class VerifyIdentityOutput {
  const VerifyIdentityOutput();
}

final class VerifyIdentitySuccess extends VerifyIdentityOutput {
  const VerifyIdentitySuccess({required this.valid});

  final bool valid;
}

final class VerifyIdentityFailed extends VerifyIdentityOutput {
  const VerifyIdentityFailed(this.error);

  final AppError error;
}
