// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:math';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/i_control_trust_gate.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/input_output/control_trust_models.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/query/trusted_device_queries.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_output.dart';

/// Implementación del gate de confianza del servidor de control.
///
/// Verifica la firma Ed25519 del cliente contra la clave pública del
/// `TrustedDevice` aceptado y firma el ACK del handshake con la identidad local.
/// Un rechazo siempre se reporta con [untrustedCode] para no revelar si el
/// `deviceId` existe.
final class ControlTrustGate implements IControlTrustGate {
  ControlTrustGate({
    required ITrustedIdentityService identity,
    required ITrustedDevicesRepository devices,
    IAppLogger logger = const NoopAppLogger(),
  }) : _identity = identity,
       _devices = devices,
       _logger = logger;

  /// Código estable de rechazo de confianza.
  static const String untrustedCode = 'control_untrusted';

  static const int _challengeLength = 32;
  static const int _nonceLength = 32;
  static const int _signatureLength = 64;
  static const int _publicKeyLength = 32;

  final ITrustedIdentityService _identity;
  final ITrustedDevicesRepository _devices;
  final IAppLogger _logger;

  @override
  List<int> newChallenge() {
    final random = Random.secure();
    return List<int>.generate(_challengeLength, (_) => random.nextInt(256));
  }

  @override
  Future<AuthenticateControlOutput> authenticate(
    AuthenticateControlInput input,
  ) async {
    if (input.deviceId.trim().isEmpty || input.client.trim().isEmpty) {
      return _reject(input.deviceId, 'invalid_identity');
    }
    if (!_isBase64OfLength(input.challenge, _challengeLength)) {
      return _reject(input.deviceId, 'invalid_challenge');
    }
    if (!_isBase64OfLength(input.nonce, _nonceLength)) {
      return _reject(input.deviceId, 'invalid_nonce');
    }
    if (input.signature.length != _signatureLength) {
      return _reject(input.deviceId, 'invalid_signature_length');
    }

    final found = await _devices.findByDeviceId(
      FindTrustedDeviceQuery(deviceId: input.deviceId),
    );

    return switch (found) {
      Failure<TrustedDevice?>(:final error) => AuthenticateControlFailed(error),
      Success<TrustedDevice?>(:final value) => await _authenticateDevice(
        value,
        input,
      ),
    };
  }

  @override
  Future<SignControlHelloOutput> signHello(SignControlHelloInput input) async {
    final ensured = await _identity.ensureIdentity(const EnsureIdentityInput());
    return switch (ensured) {
      EnsureIdentityFailed(:final error) => SignControlHelloFailed(error),
      EnsureIdentitySuccess(:final identity) => await _signHello(
        identity,
        input,
      ),
    };
  }

  Future<SignControlHelloOutput> _signHello(
    PublicIdentity identity,
    SignControlHelloInput input,
  ) async {
    final message = TrustSignedCodec.signingBytes(
      TrustOperationDomain.controlAuthAck,
      {
        'schema_version': 1,
        'device_id': identity.deviceId,
        'challenge': input.challenge,
        'client_nonce': input.clientNonce,
      },
    );

    final signed = await _identity.sign(SignIdentityInput(message: message));
    return switch (signed) {
      SignIdentitySuccess(:final signature) => SignControlHelloSuccess(
        deviceId: identity.deviceId,
        signature: signature,
      ),
      SignIdentityFailed(:final error) => SignControlHelloFailed(error),
    };
  }

  Future<AuthenticateControlOutput> _authenticateDevice(
    TrustedDevice? device,
    AuthenticateControlInput input,
  ) async {
    if (device == null || device.publicKey.length != _publicKeyLength) {
      return _reject(input.deviceId, 'unknown_device');
    }

    final message = TrustSignedCodec.signingBytes(
      TrustOperationDomain.controlAuth,
      {
        'schema_version': 1,
        'challenge': input.challenge,
        'device_id': input.deviceId,
        'client': input.client,
        'nonce': input.nonce,
      },
    );

    final verified = await _identity.verify(
      VerifyIdentityInput(
        publicKey: device.publicKey,
        message: message,
        signature: input.signature,
      ),
    );

    return switch (verified) {
      VerifyIdentitySuccess(valid: true) => AuthenticateControlSuccess(
        device: device,
      ),
      _ => _reject(input.deviceId, 'signature_invalid'),
    };
  }

  AuthenticateControlFailed _reject(String deviceId, String reason) {
    _logger.warning(
      'control_trust.rejected',
      'Control trust authentication rejected',
      data: {'deviceId': deviceId, 'code': reason},
    );
    return const AuthenticateControlFailed(InvalidOperation(untrustedCode));
  }

  static bool _isBase64OfLength(String value, int length) {
    try {
      return base64Decode(value).length == length;
    } on FormatException {
      return false;
    }
  }
}
