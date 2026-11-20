// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/nonce_store.dart';

void main() {
  late DateTime clock;

  NonceStore createStore() => NonceStore(now: () => clock);

  setUp(() {
    clock = DateTime.utc(2026, 1, 1, 12);
  });

  test('a nonce is accepted once and rejected afterwards', () {
    final store = createStore();

    expect(store.consume(scope: 'pairing-1', nonce: 'nonce-a'), isTrue);
    expect(store.consume(scope: 'pairing-1', nonce: 'nonce-a'), isFalse);
  });

  test('the same nonce in another scope is accepted', () {
    final store = createStore();

    expect(store.consume(scope: 'pairing-1', nonce: 'nonce-a'), isTrue);
    expect(store.consume(scope: 'pairing-2', nonce: 'nonce-a'), isTrue);
    expect(store.consume(scope: 'pairing-2', nonce: 'nonce-a'), isFalse);
  });

  test('a nonce expires after its TTL', () {
    final store = createStore();

    expect(store.consume(scope: 'pairing-1', nonce: 'nonce-a'), isTrue);

    clock = clock.add(const Duration(minutes: 9));
    expect(store.consume(scope: 'pairing-1', nonce: 'nonce-a'), isFalse);

    clock = clock.add(const Duration(minutes: 2));
    expect(store.consume(scope: 'pairing-1', nonce: 'nonce-a'), isTrue);
  });

  test('custom TTL is honored', () {
    final store = createStore();

    expect(
      store.consume(
        scope: 'pairing-1',
        nonce: 'nonce-a',
        ttl: const Duration(seconds: 5),
      ),
      isTrue,
    );

    clock = clock.add(const Duration(seconds: 6));
    expect(store.consume(scope: 'pairing-1', nonce: 'nonce-a'), isTrue);
  });

  test('purgeExpired frees expired entries and keeps live ones', () {
    final store = createStore();

    expect(store.consume(scope: 'pairing-1', nonce: 'live'), isTrue);
    expect(
      store.consume(
        scope: 'pairing-1',
        nonce: 'short',
        ttl: const Duration(minutes: 1),
      ),
      isTrue,
    );

    clock = clock.add(const Duration(minutes: 2));
    store.purgeExpired();

    // La entrada vencida se liberó; la vigente sigue registrada.
    expect(store.consume(scope: 'pairing-1', nonce: 'short'), isTrue);
    expect(store.consume(scope: 'pairing-1', nonce: 'live'), isFalse);

    clock = clock.add(const Duration(minutes: 20));
    store.purgeExpired();
    expect(store.consume(scope: 'pairing-1', nonce: 'live'), isTrue);
  });
}
