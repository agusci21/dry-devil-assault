// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/trusted_identity_service.dart';

void main() {
  const crypto = CryptoEngine();

  Future<LocalIdentity> makeIdentity({String name = 'node-a'}) async {
    final keys = await crypto.generateKeyPair();
    return LocalIdentity(
      deviceId: crypto.guidV4(),
      publicKey: keys.publicKey,
      privateKey: keys.privateKey,
      keyId: crypto.sha256Hex(keys.publicKey),
      createdAt: DateTime.utc(2026),
      name: name,
    );
  }

  test('ensureIdentity creates once and caches the identity', () async {
    final identity = await makeIdentity();
    final store = _FakeIdentityStore(created: identity);
    final service = TrustedIdentityService(
      store: store,
      crypto: crypto,
      name: 'node-a',
    );

    final output = await service.ensureIdentity(const EnsureIdentityInput());

    expect(output, isA<EnsureIdentitySuccess>());
    final public = (output as EnsureIdentitySuccess).identity;
    expect(public.deviceId, identity.deviceId);
    expect(public.keyId, identity.keyId);
    expect(public.name, 'node-a');
    expect(store.createCalls, 1);
    expect(store.lastCreatedName, 'node-a');

    await service.ensureIdentity(const EnsureIdentityInput());

    expect(store.createCalls, 1);
  });

  test('ensureIdentity reuses an identity that already exists', () async {
    final identity = await makeIdentity();
    final store = _FakeIdentityStore(existing: identity);
    final service = TrustedIdentityService(
      store: store,
      crypto: crypto,
      name: 'node-a',
    );

    final output = await service.ensureIdentity(const EnsureIdentityInput());

    expect(output, isA<EnsureIdentitySuccess>());
    expect(
      (output as EnsureIdentitySuccess).identity.deviceId,
      identity.deviceId,
    );
    expect(store.createCalls, 0);
  });

  test('signs and verifies with the local identity', () async {
    final identity = await makeIdentity();
    final store = _FakeIdentityStore(existing: identity);
    final service = TrustedIdentityService(
      store: store,
      crypto: crypto,
      name: 'node-a',
    );
    await service.ensureIdentity(const EnsureIdentityInput());
    final message = utf8.encode('dry-devil/trusted/v1');

    final signed = await service.sign(SignIdentityInput(message: message));

    expect(signed, isA<SignIdentitySuccess>());
    final signature = (signed as SignIdentitySuccess).signature;

    final valid = await service.verify(
      VerifyIdentityInput(
        publicKey: identity.publicKey,
        message: message,
        signature: signature,
      ),
    );

    expect(valid, isA<VerifyIdentitySuccess>());
    expect((valid as VerifyIdentitySuccess).valid, isTrue);

    final invalid = await service.verify(
      VerifyIdentityInput(
        publicKey: identity.publicKey,
        message: utf8.encode('dry-devil/trusted/v2'),
        signature: signature,
      ),
    );

    expect((invalid as VerifyIdentitySuccess).valid, isFalse);
  });

  test('maps a store failure to EnsureIdentityFailed', () async {
    const failure = InvalidOperation('identity_corrupt');
    final store = _FakeIdentityStore(readFailure: failure);
    final service = TrustedIdentityService(
      store: store,
      crypto: crypto,
      name: 'node-a',
    );

    final output = await service.ensureIdentity(const EnsureIdentityInput());

    expect(output, isA<EnsureIdentityFailed>());
    expect((output as EnsureIdentityFailed).error.code, 'identity_corrupt');
    expect(store.createCalls, 0);
  });

  test('maps a creation failure to EnsureIdentityFailed', () async {
    const failure = CouldNotExecute('identity_write_failed');
    final store = _FakeIdentityStore(createFailure: failure);
    final service = TrustedIdentityService(
      store: store,
      crypto: crypto,
      name: 'node-a',
    );

    final output = await service.ensureIdentity(const EnsureIdentityInput());

    expect(output, isA<EnsureIdentityFailed>());
    expect(
      (output as EnsureIdentityFailed).error.code,
      'identity_write_failed',
    );
    expect(store.createCalls, 1);
  });

  test('the public output never exposes the private seed', () async {
    final identity = await makeIdentity();
    final store = _FakeIdentityStore(existing: identity);
    final service = TrustedIdentityService(
      store: store,
      crypto: crypto,
      name: 'node-a',
    );

    final output = await service.ensureIdentity(const EnsureIdentityInput());
    final public = (output as EnsureIdentitySuccess).identity;

    expect(public, isNot(isA<LocalIdentity>()));
    expect(public.publicKey, identity.publicKey);
    expect(
      public.toString(),
      isNot(contains(base64Encode(identity.privateKey))),
    );
  });
}

final class _FakeIdentityStore implements IIdentityStore {
  _FakeIdentityStore({
    this.existing,
    this.created,
    this.readFailure,
    this.createFailure,
  });

  final LocalIdentity? existing;
  final LocalIdentity? created;
  final AppError? readFailure;
  final AppError? createFailure;

  int createCalls = 0;
  String? lastCreatedName;

  @override
  Future<Result<LocalIdentity?>> read() async {
    final failure = readFailure;
    if (failure != null) return Failure<LocalIdentity?>(failure);
    return Success<LocalIdentity?>(existing);
  }

  @override
  Future<Result<LocalIdentity>> createIfAbsent({required String name}) async {
    createCalls++;
    lastCreatedName = name;
    final failure = createFailure;
    if (failure != null) return Failure<LocalIdentity>(failure);
    final value = created;
    if (value == null) {
      return const Failure<LocalIdentity>(InvalidOperation('identity_missing'));
    }
    return Success<LocalIdentity>(value);
  }

  @override
  Future<Result<String?>> readRaw() async => const Success<String?>(null);
}
