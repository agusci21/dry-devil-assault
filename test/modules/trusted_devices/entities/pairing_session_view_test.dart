// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';

const String _localFingerprint =
    'aa11bb22cc33dd44ee55ff6600778899aabbccddeeff00112233445566778899';
const String _peerFingerprint =
    'ffeeddccbbaa99887766554433221100ffeeddccbbaa99887766554433221100';

List<int> _peerPublicKey() => List<int>.generate(32, (index) => index);

PairingSessionView _view() => PairingSessionView(
  pairingId: 'pair-1',
  role: PairingRole.initiator,
  phase: PairingPhase.awaitingRemoteConfirm,
  transport: PairingTransport.http,
  localDeviceId: 'dev-local',
  localName: 'Pi de campo',
  localFingerprint: _localFingerprint,
  peerDeviceId: 'dev-peer',
  peerName: 'Portátil',
  peerFingerprint: _peerFingerprint,
  peerPublicKey: _peerPublicKey(),
  sas: '123456',
  localConfirmed: true,
  remoteConfirmed: false,
  createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  expiresAt: DateTime.utc(2026, 1, 2, 3, 6, 5),
  lastError: 'timeout',
  peerEndpoints: const [
    TrustedEndpoint(
      transport: PairingTransport.http,
      host: '10.0.0.5',
      port: 8765,
    ),
    TrustedEndpoint(transport: PairingTransport.bt, host: 'AA:BB:CC:DD:EE:FF'),
  ],
);

Map<String, dynamic> _validMap() => _view().toMap();

void main() {
  test('round-trips toMap/fromMap with every public field', () {
    final view = _view();
    final restored = PairingSessionView.fromMap(view.toMap());

    expect(restored, view);
    expect(restored!.peerPublicKey, _peerPublicKey());
    expect(restored.role, PairingRole.initiator);
    expect(restored.phase, PairingPhase.awaitingRemoteConfirm);
    expect(restored.transport, PairingTransport.http);
    expect(restored.peerEndpoints, hasLength(2));
    expect(restored.peerEndpoints.first.host, '10.0.0.5');
    expect(restored.peerEndpoints.last.transport, PairingTransport.bt);
    expect(restored.lastError, 'timeout');
  });

  test('serializes the canonical snake_case shape', () {
    final map = _view().toMap();

    expect(map['pairing_id'], 'pair-1');
    expect(map['role'], 'initiator');
    expect(map['phase'], 'awaiting_remote_confirm');
    expect(map['transport'], 'http');
    expect(map['peer_public_key'], base64Encode(_peerPublicKey()));
    expect(map['sas'], '123456');
    expect(map['created_at'], '2026-01-02T03:04:05.000Z');
    expect(map['expires_at'], '2026-01-02T03:06:05.000Z');
    expect(map['peer_endpoints'], hasLength(2));
    expect(map.containsKey('local_nonce'), isFalse);
    expect(map.containsKey('peer_nonce'), isFalse);
  });

  test('treats an absent peer_endpoints as an empty list', () {
    final map = _validMap()..remove('peer_endpoints');

    final restored = PairingSessionView.fromMap(map);

    expect(restored, isNotNull);
    expect(restored!.peerEndpoints, isEmpty);
  });

  test('accepts an absent last_error as null', () {
    final map = _validMap()..remove('last_error');

    final restored = PairingSessionView.fromMap(map);

    expect(restored, isNotNull);
    expect(restored!.lastError, isNull);
  });

  test('rejects invalid maps with null', () {
    final invalidMaps = <String, Map<String, dynamic> Function()>{
      'missing pairing_id': () => _validMap()..remove('pairing_id'),
      'empty local_device_id': () => _validMap()..['local_device_id'] = ' ',
      'unknown role': () => _validMap()..['role'] = 'observer',
      'unknown phase': () => _validMap()..['phase'] = 'sleeping',
      'unknown transport': () => _validMap()..['transport'] = 'udp',
      'sas too short': () => _validMap()..['sas'] = '12345',
      'sas not numeric': () => _validMap()..['sas'] = '12a456',
      'sas not a string': () => _validMap()..['sas'] = 123456,
      'peer key bad base64': () =>
          _validMap()..['peer_public_key'] = 'no-es-base64!!',
      'peer key wrong length': () =>
          _validMap()
            ..['peer_public_key'] = base64Encode(List<int>.filled(31, 7)),
      'peer key missing': () => _validMap()..remove('peer_public_key'),
      'created_at invalid': () => _validMap()..['created_at'] = 'ayer',
      'expires_at invalid': () => _validMap()..['expires_at'] = '03/04/2026',
      'local_confirmed not bool': () => _validMap()..['local_confirmed'] = 'si',
      'remote_confirmed missing': () => _validMap()..remove('remote_confirmed'),
      'last_error not a string': () => _validMap()..['last_error'] = 42,
      'endpoints not a list': () => _validMap()..['peer_endpoints'] = 'nope',
      'endpoint without HTTP port': () => _validMap()
        ..['peer_endpoints'] = [
          {'transport': 'http', 'host': '10.0.0.5'},
        ],
      'endpoint BT with port': () => _validMap()
        ..['peer_endpoints'] = [
          {'transport': 'bt', 'host': 'AA:BB:CC:DD:EE:FF', 'port': 1},
        ],
    };

    for (final entry in invalidMaps.entries) {
      expect(
        PairingSessionView.fromMap(entry.value()),
        isNull,
        reason: 'should reject ${entry.key}',
      );
    }
  });

  test('toString does not dump the peer public key', () {
    final view = _view();

    expect(view.toString(), contains('dev-peer'));
    expect(view.toString(), isNot(contains(base64Encode(_peerPublicKey()))));
  });
}
