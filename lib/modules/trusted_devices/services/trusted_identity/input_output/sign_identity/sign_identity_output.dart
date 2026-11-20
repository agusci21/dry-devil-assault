// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de `ITrustedIdentityService.sign`.
sealed class SignIdentityOutput {
  const SignIdentityOutput();
}

final class SignIdentitySuccess extends SignIdentityOutput {
  SignIdentitySuccess({required List<int> signature})
    : signature = List<int>.unmodifiable(signature);

  final List<int> signature;
}

final class SignIdentityFailed extends SignIdentityOutput {
  const SignIdentityFailed(this.error);

  final AppError error;
}
