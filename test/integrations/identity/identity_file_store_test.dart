// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/identity/identity_file_store.dart';

void main() {
  const crypto = CryptoEngine();
  late Directory root;
  late IdentityFileStore store;

  File identityFile() =>
      File('${root.path}/${IdentityFileStore.defaultFileName}');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('identity_store_');
    store = IdentityFileStore(rootPath: root.path, crypto: crypto);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('creates and reads the identity from disk', () async {
    final created = (await store.createIfAbsent(name: 'node-a')).valueOrNull;

    expect(created, isNotNull);
    final identity = created!;
    expect(identity.name, 'node-a');
    expect(identity.deviceId, isNotEmpty);
    expect(identity.publicKey, hasLength(32));
    expect(identity.privateKey, hasLength(32));
    expect(await identityFile().exists(), isTrue);

    final read = (await store.read()).valueOrNull;

    expect(read, isNotNull);
    final reloaded = read!;
    expect(reloaded.deviceId, identity.deviceId);
    expect(reloaded.publicKey, identity.publicKey);
    expect(reloaded.privateKey, identity.privateKey);
  });

  test('two reads return the same id, keys and fingerprint', () async {
    await store.createIfAbsent(name: 'node-a');

    final first = (await store.read()).valueOrNull!;
    final second = (await store.read()).valueOrNull!;

    expect(first.deviceId, second.deviceId);
    expect(first.publicKey, second.publicKey);
    expect(first.keyId, second.keyId);
    expect(first.fingerprint, second.fingerprint);
  });

  test('keyId is the lowercase SHA-256 of the public key', () async {
    final identity = (await store.createIfAbsent(name: 'node-a')).valueOrNull!;

    expect(identity.keyId, crypto.sha256Hex(identity.publicKey));
    expect(identity.keyId, matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('stores the identity file with 0600 permissions on Linux', () async {
    if (!Platform.isLinux) return;

    await store.createIfAbsent(name: 'node-a');

    final mode = identityFile().statSync().mode & 0x1FF;
    expect(mode, 0x180);
  });

  test('fails closed on corrupt JSON and never regenerates it', () async {
    await identityFile().parent.create(recursive: true);
    await identityFile().writeAsString('{not-json');

    final created = await store.createIfAbsent(name: 'node-a');

    expect(created.isFailure, isTrue);
    expect(created.errorOrNull?.code, 'identity_corrupt');
    expect(await identityFile().readAsString(), '{not-json');

    final read = await store.read();

    expect(read.isFailure, isTrue);
    expect(read.errorOrNull?.code, 'identity_corrupt');
  });

  test('does not expose the private key in toString', () async {
    final identity = (await store.createIfAbsent(name: 'node-a')).valueOrNull!;

    expect(identity.toString(), contains('privateKey: <redacted>'));
    expect(
      identity.toString(),
      isNot(contains(base64Encode(identity.privateKey))),
    );
  });
}
