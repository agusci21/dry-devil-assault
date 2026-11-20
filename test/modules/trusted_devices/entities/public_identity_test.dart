// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';

const String _keyId =
    'aa11bb22cc33dd44ee55ff6600778899aabbccddeeff00112233445566778899';

List<int> _publicKey() => List<int>.generate(32, (index) => index);

PublicIdentity _identity() => PublicIdentity(
  deviceId: 'dev-local',
  publicKey: _publicKey(),
  keyId: _keyId,
  createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  name: 'Pi de campo',
  schemaVersion: 1,
  algorithm: 'ed25519',
);

Map<String, dynamic> _validMap() => _identity().toMap();

void main() {
  test('round-trips toMap/fromMap', () {
    final identity = _identity();
    final restored = PublicIdentity.fromMap(identity.toMap());

    expect(restored, identity);
    expect(restored!.publicKey, _publicKey());
    expect(restored.fingerprint, _keyId);
  });

  test('serializes the canonical map shape', () {
    final map = _identity().toMap();

    expect(map['device_id'], 'dev-local');
    expect(map['public_key'], base64Encode(_publicKey()));
    expect(map['key_id'], _keyId);
    expect(map['fingerprint'], _keyId);
    expect(map['created_at'], '2026-01-02T03:04:05.000Z');
    expect(map['name'], 'Pi de campo');
    expect(map['schema_version'], 1);
    expect(map['algorithm'], 'ed25519');
    expect(map.containsKey('private_key'), isFalse);
  });

  test('normalizes an uppercase fingerprint', () {
    final map = _validMap()
      ..['key_id'] = _keyId.toUpperCase()
      ..['fingerprint'] = _keyId.toUpperCase();

    expect(PublicIdentity.fromMap(map)?.keyId, _keyId);
  });

  test('rejects invalid maps with null', () {
    final invalidMaps = <String, Map<String, dynamic> Function()>{
      'missing device_id': () => _validMap()..remove('device_id'),
      'empty name': () => _validMap()..['name'] = '  ',
      'public key bad base64': () =>
          _validMap()..['public_key'] = 'no-es-base64!!',
      'public key wrong length': () =>
          _validMap()..['public_key'] = base64Encode(List<int>.filled(31, 7)),
      'key_id not hex': () => _validMap()..['key_id'] = 'z' * 64,
      'key_id wrong length': () => _validMap()..['key_id'] = 'aa',
      'fingerprint mismatch': () => _validMap()..['fingerprint'] = 'bb' * 32,
      'created_at invalid': () => _validMap()..['created_at'] = 'ayer',
      'schema_version zero': () => _validMap()..['schema_version'] = 0,
      'schema_version not int': () => _validMap()..['schema_version'] = '1',
      'empty algorithm': () => _validMap()..['algorithm'] = '',
    };

    for (final entry in invalidMaps.entries) {
      expect(
        PublicIdentity.fromMap(entry.value()),
        isNull,
        reason: 'should reject ${entry.key}',
      );
    }
  });

  test('toString does not dump the public key', () {
    final identity = _identity();

    expect(identity.toString(), contains('dev-local'));
    expect(identity.toString(), isNot(contains(base64Encode(_publicKey()))));
  });
}
