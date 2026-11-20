// SPDX-License-Identifier: AGPL-3.0-or-later

/// Entrada de `ITrustedIdentityService.verify`.
final class VerifyIdentityInput {
  VerifyIdentityInput({
    required List<int> publicKey,
    required List<int> message,
    required List<int> signature,
  }) : publicKey = List<int>.unmodifiable(publicKey),
       message = List<int>.unmodifiable(message),
       signature = List<int>.unmodifiable(signature);

  final List<int> publicKey;
  final List<int> message;
  final List<int> signature;
}
