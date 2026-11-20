// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_output.dart';

/// [ITrustedIdentityService] sobre [IIdentityStore] + [ICryptoEngine].
///
/// La identidad se carga/crea una sola vez y queda cacheada en memoria. Los
/// fallos del almacén se propagan como `AppError` en el output; no se
/// regenera la identidad ante un archivo corrupto.
final class TrustedIdentityService implements ITrustedIdentityService {
  TrustedIdentityService({
    required IIdentityStore store,
    required ICryptoEngine crypto,
    String name = AppConstants.appName,
  }) : _store = store,
       _crypto = crypto,
       _name = name;

  final IIdentityStore _store;
  final ICryptoEngine _crypto;
  final String _name;

  LocalIdentity? _cached;
  Future<Result<LocalIdentity>>? _pending;

  @override
  Future<EnsureIdentityOutput> ensureIdentity(EnsureIdentityInput input) async {
    final identity = await _identity();
    return identity.fold(
      onSuccess: (value) =>
          EnsureIdentitySuccess(identity: value.publicIdentity),
      onFailure: EnsureIdentityFailed.new,
    );
  }

  @override
  Future<SignIdentityOutput> sign(SignIdentityInput input) async {
    final identity = await _identity();
    switch (identity) {
      case Failure<LocalIdentity>(:final error):
        return SignIdentityFailed(error);
      case Success<LocalIdentity>(:final value):
        try {
          final signature = await _crypto.sign(input.message, value.privateKey);
          return SignIdentitySuccess(signature: signature);
        } on Object {
          return const SignIdentityFailed(
            UnexpectedError('identity_sign_failed'),
          );
        }
    }
  }

  @override
  Future<VerifyIdentityOutput> verify(VerifyIdentityInput input) async {
    try {
      final valid = await _crypto.verify(
        input.publicKey,
        input.message,
        input.signature,
      );
      return VerifyIdentitySuccess(valid: valid);
    } on Object {
      // Una firma malformada es inválida, no un fallo de la operación.
      return const VerifyIdentitySuccess(valid: false);
    }
  }

  Future<Result<LocalIdentity>> _identity() {
    final cached = _cached;
    if (cached != null) return Future.value(Success(cached));

    final pending = _pending;
    if (pending != null) return pending;

    final future = _loadOrCreate();
    _pending = future;
    return future.whenComplete(() => _pending = null);
  }

  Future<Result<LocalIdentity>> _loadOrCreate() async {
    final read = await _store.read();
    switch (read) {
      case Failure<LocalIdentity?>(:final error):
        return Failure(error);
      case Success<LocalIdentity?>(:final value):
        if (value != null) {
          _cached = value;
          return Success(value);
        }
    }

    final created = await _store.createIfAbsent(name: _name);
    return created.fold(
      onSuccess: (identity) {
        _cached = identity;
        return Success(identity);
      },
      onFailure: (error) => Failure(error),
    );
  }
}
