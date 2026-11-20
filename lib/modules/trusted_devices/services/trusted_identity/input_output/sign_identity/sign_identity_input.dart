// SPDX-License-Identifier: AGPL-3.0-or-later

/// Entrada de `ITrustedIdentityService.sign`.
final class SignIdentityInput {
  SignIdentityInput({required List<int> message})
    : message = List<int>.unmodifiable(message);

  final List<int> message;
}
