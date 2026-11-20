// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_event_bus/trust_event_bus.dart';

TrustEvent _publish(TrustEventBus bus, {String deviceId = 'dev-peer'}) =>
    bus.publish(
      kind: TrustEventKind.pingSent,
      deviceId: deviceId,
      deviceName: 'Portátil',
      transport: PairingTransport.http,
      message: 'ping',
    );

void main() {
  test('assigns incremental ids and the injected timestamp', () {
    final now = DateTime.utc(2026, 1, 2, 3, 4, 5);
    final bus = TrustEventBus(now: () => now);

    final first = _publish(bus);
    final second = _publish(bus);

    expect(first.id, 1);
    expect(second.id, 2);
    expect(first.at, now);
    expect(second.at, now);
    expect(bus.since(null), [first, second]);
    bus.dispose();
  });

  test('since returns only events newer than the cursor', () {
    final bus = TrustEventBus();
    final first = _publish(bus);
    final second = _publish(bus);
    final third = _publish(bus);

    expect(bus.since(null), [first, second, third]);
    expect(bus.since(0), [first, second, third]);
    expect(bus.since(first.id), [second, third]);
    expect(bus.since(third.id), isEmpty);
    bus.dispose();
  });

  test('keeps only the last maxEvents events in the ring', () {
    final bus = TrustEventBus(maxEvents: 3);

    for (var index = 0; index < 5; index++) {
      _publish(bus);
    }

    expect(bus.since(null).map((event) => event.id), [3, 4, 5]);
    expect(bus.since(1).map((event) => event.id), [3, 4, 5]);
    expect(bus.since(3).map((event) => event.id), [4, 5]);
    bus.dispose();
  });

  test('starts empty', () {
    final bus = TrustEventBus();

    expect(bus.since(null), isEmpty);
    expect(bus.since(0), isEmpty);
    bus.dispose();
  });

  test('emits published events on a broadcast stream', () async {
    final bus = TrustEventBus();
    final received = <TrustEvent>[];
    final subscription = bus.stream.listen(received.add);

    final first = _publish(bus);
    final second = _publish(bus, deviceId: 'dev-other');
    await pumpEventQueue();

    expect(bus.stream.isBroadcast, isTrue);
    expect(received, [first, second]);
    await subscription.cancel();
    bus.dispose();
  });

  test('dispose closes the stream and is idempotent', () async {
    final bus = TrustEventBus();
    var done = false;
    final subscription = bus.stream.listen((_) {}, onDone: () => done = true);

    bus.dispose();
    bus.dispose();
    await pumpEventQueue();

    expect(done, isTrue);
    expect(() => _publish(bus), throwsA(isA<StateError>()));
    await subscription.cancel();
  });

  test('rejects a non-positive maxEvents', () {
    expect(() => TrustEventBus(maxEvents: 0), throwsArgumentError);
    expect(() => TrustEventBus(maxEvents: -1), throwsArgumentError);
  });
}
