// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

const String _fingerprint =
    'aa11bb22cc33dd44ee55ff6600778899aabbccddeeff00112233445566778899';

List<int> _publicKey() => List<int>.generate(32, (index) => index);

Map<String, dynamic> _validMap() => {
  'id': 'local-1',
  'device_id': 'dev-peer-1',
  'label': 'Portátil de campo',
  'fingerprint': _fingerprint,
  'transport': 'http',
  'paired_at': '2026-01-02T03:04:05.000Z',
  'last_seen_at': '2026-01-03T04:05:06.000Z',
  'address': '192.168.1.10',
  'port': 8765,
  'public_key': base64Encode(_publicKey()),
  'endpoints': [
    {
      'transport': 'http',
      'host': '192.168.1.10',
      'port': 8765,
      'priority': 1,
      'last_ok_at': '2026-01-03T04:05:06.000Z',
    },
    {'transport': 'bt', 'host': 'AA:BB:CC:DD:EE:FF'},
  ],
  'last_transport': 'http',
};

void main() {
  test('round-trips toMap/fromMap with key, endpoints and last transport', () {
    final device = _parse();
    final restored = TrustedDevice.fromMap(device!.toMap());

    expect(restored, device);
    expect(restored!.publicKey, _publicKey());
    expect(restored.endpoints, hasLength(2));
    expect(restored.endpoints.first.transport, PairingTransport.http);
    expect(restored.endpoints.last.transport, PairingTransport.bt);
    expect(restored.lastTransport, PairingTransport.http);
    expect(restored.address, '192.168.1.10');
    expect(restored.port, 8765);
    expect(restored.transport, TrustTransport.http);
  });

  test('serializes the canonical map shape', () {
    final map = _parse()!.toMap();

    expect(map['id'], 'local-1');
    expect(map['device_id'], 'dev-peer-1');
    expect(map['transport'], 'http');
    expect(map['last_transport'], 'http');
    expect(map['public_key'], base64Encode(_publicKey()));
    expect(map['paired_at'], '2026-01-02T03:04:05.000Z');
  });

  test('accepts legacy maps without the new fields', () {
    final map = _validMap()
      ..remove('public_key')
      ..remove('endpoints')
      ..remove('last_transport');

    final device = TrustedDevice.fromMap(map);

    expect(device, isNotNull);
    expect(device!.publicKey, isEmpty);
    expect(device.endpoints, isEmpty);
    expect(device.lastTransport, isNull);
    expect(device.address, '192.168.1.10');
    expect(device.port, 8765);
  });

  test('falls back to device_id and derives address/port from first HTTP', () {
    final map = _validMap()
      ..remove('id')
      ..remove('address')
      ..remove('port')
      ..remove('label')
      ..['endpoints'] = [
        {'transport': 'bt', 'host': 'AA:BB:CC:DD:EE:FF'},
        {'transport': 'http', 'host': '10.0.0.5', 'port': 9000},
      ];

    final device = TrustedDevice.fromMap(map);

    expect(device, isNotNull);
    expect(device!.id, 'dev-peer-1');
    expect(device.label, 'dev-peer-1');
    expect(device.address, '10.0.0.5');
    expect(device.port, 9000);
  });

  test('normalizes an uppercase fingerprint', () {
    final map = _validMap()..['fingerprint'] = _fingerprint.toUpperCase();

    expect(TrustedDevice.fromMap(map)?.fingerprint, _fingerprint);
  });

  test('rejects invalid fields with null', () {
    final invalidMaps = <String, Map<String, dynamic> Function()>{
      'missing device_id': () => _validMap()..remove('device_id'),
      'fingerprint not hex': () => _validMap()..['fingerprint'] = 'z' * 64,
      'fingerprint wrong length': () => _validMap()..['fingerprint'] = 'aa',
      'transport unknown': () => _validMap()..['transport'] = 'nfc',
      'paired_at invalid': () => _validMap()..['paired_at'] = 'ayer',
      'last_seen_at invalid': () =>
          _validMap()..['last_seen_at'] = '03/04/2026',
      'public key bad base64': () =>
          _validMap()..['public_key'] = 'no-es-base64!!',
      'public key wrong length': () =>
          _validMap()..['public_key'] = base64Encode(List<int>.filled(31, 7)),
      'endpoints not a list': () => _validMap()..['endpoints'] = 'nope',
      'endpoint without HTTP port': () => _validMap()
        ..['endpoints'] = [
          {'transport': 'http', 'host': '10.0.0.5'},
        ],
      'endpoint BT with port': () => _validMap()
        ..['endpoints'] = [
          {'transport': 'bt', 'host': 'AA:BB:CC:DD:EE:FF', 'port': 1},
        ],
      'last_transport unknown': () => _validMap()..['last_transport'] = 'nfc',
      'port out of range': () => _validMap()..['port'] = 70000,
    };

    for (final entry in invalidMaps.entries) {
      expect(
        TrustedDevice.fromMap(entry.value()),
        isNull,
        reason: 'should reject ${entry.key}',
      );
    }
  });

  test('toString does not dump the public key', () {
    final device = _parse()!;

    expect(device.toString(), contains('dev-peer-1'));
    expect(device.toString(), isNot(contains(base64Encode(_publicKey()))));
  });
}

TrustedDevice? _parse() => TrustedDevice.fromMap(_validMap());
