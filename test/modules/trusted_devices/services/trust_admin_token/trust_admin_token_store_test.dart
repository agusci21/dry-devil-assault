// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';

void main() {
  late Directory temp;
  late TrustAdminTokenStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('trust-admin-token-');
    store = TrustAdminTokenStore(
      rootPath: '${temp.path}/nested',
      crypto: const CryptoEngine(),
    );
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('ensure creates the directory and a 43-char token', () async {
    final result = await store.ensure();

    expect(result, isA<Success<String>>());
    final token = (result as Success<String>).value;
    expect(token.length, TrustAdminTokenStore.tokenLength);
    expect(Directory('${temp.path}/nested').existsSync(), isTrue);
    expect(File(store.path).existsSync(), isTrue);
    expect(store.path, endsWith('/${TrustAdminTokenStore.fileName}'));
  });

  test('read returns the same token and is idempotent', () async {
    final first = (await store.ensure() as Success<String>).value;
    final second = (await store.ensure() as Success<String>).value;
    final read = await store.read();

    expect(second, first);
    expect(read, isA<Success<String>>());
    expect((read as Success<String>).value, first);
    expect(await File(store.path).readAsString(), first);
  });

  test('the token file is created with 0600 permissions', () async {
    await store.ensure();

    final stat = await File(store.path).stat();
    expect(stat.mode & 0x1FF, 0x180);
  });

  test('a corrupt token fails closed without regenerating', () async {
    final file = File(store.path);
    await file.parent.create(recursive: true);
    await file.writeAsString('corrupt');

    final ensured = await store.ensure();
    final read = await store.read();

    final ensureError = (ensured as Failure<String>).error;
    final readError = (read as Failure<String>).error;
    expect(ensureError, isA<InvalidOperation>());
    expect(ensureError.code, 'trust_admin_token_invalid');
    expect(readError, isA<InvalidOperation>());
    expect(readError.code, 'trust_admin_token_invalid');
    expect(await file.readAsString(), 'corrupt');
  });

  test('a long token with invalid characters is rejected', () async {
    final file = File(store.path);
    await file.parent.create(recursive: true);
    await file.writeAsString('${'a' * 40}!');

    final ensured = await store.ensure();

    expect(ensured, isA<Failure<String>>());
    expect(
      (ensured as Failure<String>).error.code,
      'trust_admin_token_invalid',
    );
  });

  test('reading a missing token returns NotFound', () async {
    final result = await store.read();

    expect(result, isA<Failure<String>>());
    final error = (result as Failure<String>).error;
    expect(error, isA<NotFound>());
    expect(error.code, 'trust_admin_token_missing');
  });
}
