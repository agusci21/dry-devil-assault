// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Entrada de `IControlTrustGate.authenticate`.
///
/// `challenge` y `nonce` viajan en base64; la firma es Ed25519 (64 bytes). El
/// gate valida las longitudes antes de tocar la identidad del par.
final class AuthenticateControlInput {
  AuthenticateControlInput({
    required this.challenge,
    required this.deviceId,
    required this.client,
    required this.nonce,
    required List<int> signature,
  }) : signature = List<int>.unmodifiable(signature);

  final String challenge;
  final String deviceId;
  final String client;
  final String nonce;
  final List<int> signature;
}

/// Resultado de `IControlTrustGate.authenticate`.
sealed class AuthenticateControlOutput {
  const AuthenticateControlOutput();
}

final class AuthenticateControlSuccess extends AuthenticateControlOutput {
  const AuthenticateControlSuccess({required this.device});

  /// Dispositivo de confianza que firmó el challenge. Su rol se lee de
  /// [TrustedDevice.role].
  final TrustedDevice device;
}

final class AuthenticateControlFailed extends AuthenticateControlOutput {
  const AuthenticateControlFailed(this.error);

  final AppError error;
}

/// Entrada de `IControlTrustGate.signHello`.
final class SignControlHelloInput {
  const SignControlHelloInput({
    required this.challenge,
    required this.clientNonce,
  });

  final String challenge;
  final String clientNonce;
}

/// Resultado de `IControlTrustGate.signHello`.
sealed class SignControlHelloOutput {
  const SignControlHelloOutput();
}

final class SignControlHelloSuccess extends SignControlHelloOutput {
  SignControlHelloSuccess({
    required this.deviceId,
    required List<int> signature,
  }) : signature = List<int>.unmodifiable(signature);

  final String deviceId;
  final List<int> signature;
}

final class SignControlHelloFailed extends SignControlHelloOutput {
  const SignControlHelloFailed(this.error);

  final AppError error;
}
