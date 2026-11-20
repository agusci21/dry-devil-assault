// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

TrustEvent _event() => TrustEvent(
  id: 7,
  kind: TrustEventKind.pingSent,
  deviceId: 'dev-peer',
  deviceName: 'Portátil',
  transport: PairingTransport.http,
  message: 'detalle',
  at: DateTime.utc(2026, 1, 2, 3, 4, 5),
);

Map<String, dynamic> _validMap() => _event().toMap();

void main() {
  test('round-trips toMap/fromMap', () {
    final event = _event();
    final restored = TrustEvent.fromMap(event.toMap());

    expect(restored, event);
    expect(restored!.kind, TrustEventKind.pingSent);
    expect(restored.transport, PairingTransport.http);
    expect(restored.at, DateTime.utc(2026, 1, 2, 3, 4, 5));
  });

  test('serializes the canonical wire shape', () {
    final map = _event().toMap();

    expect(map['id'], 7);
    expect(map['kind'], 'ping_sent');
    expect(map['device_id'], 'dev-peer');
    expect(map['device_name'], 'Portátil');
    expect(map['transport'], 'http');
    expect(map['message'], 'detalle');
    expect(map['at'], '2026-01-02T03:04:05.000Z');
  });

  test('every kind has a stable wire name and parses back', () {
    for (final kind in TrustEventKind.values) {
      expect(kind.wireName, isNotEmpty);
      expect(TrustEventKind.tryParse(kind.wireName), kind);
    }
    expect(TrustEventKind.tryParse('unknown'), isNull);
  });

  test('rejects invalid maps with null', () {
    final invalidMaps = <String, Map<String, dynamic> Function()>{
      'id zero': () => _validMap()..['id'] = 0,
      'id not int': () => _validMap()..['id'] = '7',
      'unknown kind': () => _validMap()..['kind'] = 'exploded',
      'empty device_id': () => _validMap()..['device_id'] = ' ',
      'missing device_name': () => _validMap()..remove('device_name'),
      'unknown transport': () => _validMap()..['transport'] = 'nfc',
      'message not a string': () => _validMap()..['message'] = 1,
      'at invalid': () => _validMap()..['at'] = 'ayer',
    };

    for (final entry in invalidMaps.entries) {
      expect(
        TrustEvent.fromMap(entry.value()),
        isNull,
        reason: 'should reject ${entry.key}',
      );
    }
  });

  test('toString is safe and informative', () {
    final text = _event().toString();

    expect(text, contains('ping_sent'));
    expect(text, contains('dev-peer'));
    expect(text, isNot(contains('detalle')));
  });
}
