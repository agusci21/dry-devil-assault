// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';

void main() {
  const crypto = CryptoEngine();

  List<int> fixedBytes(int seed, [int length = 32]) =>
      List<int>.generate(length, (index) => (seed + index) % 256);

  TrustPingPayload ping({List<int>? signature}) => TrustPingPayload(
    pingId: '11111111-2222-4333-8444-555555555555',
    senderDeviceId: 'sender-1',
    senderName: 'Dry Devil A',
    senderNonce: fixedBytes(0),
    transport: PairingTransport.http,
    signature: signature,
  );

  TrustPongPayload pong({List<int>? signature}) => TrustPongPayload(
    pingId: '11111111-2222-4333-8444-555555555555',
    responderDeviceId: 'responder-1',
    responderName: 'Dry Devil B',
    responderNonce: fixedBytes(40),
    transport: PairingTransport.bt,
    signature: signature,
  );

  TrustUnpairPayload unpair({List<int>? signature}) => TrustUnpairPayload(
    unpairId: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
    senderDeviceId: 'sender-1',
    senderName: 'Dry Devil A',
    targetDeviceId: 'target-1',
    senderNonce: fixedBytes(80),
    signature: signature,
  );

  Map<String, dynamic> asJson(Map<String, dynamic> map) =>
      Map<String, dynamic>.from(map);

  void expectInvalid(Result<Map<String, dynamic>> result) {
    expect(result, isA<Failure<Map<String, dynamic>>>());
    final error = result.errorOrNull;
    expect(error, isA<InvalidOperation>());
    expect(error?.code, TrustSignedCodec.invalidCode);
  }

  group('TrustSignedCodec', () {
    test('encodes recursively sorted keys without spaces', () {
      final wire = utf8.decode(
        TrustSignedCodec.encode(<String, dynamic>{
          'z': <String, dynamic>{'b': 2, 'a': 1},
          'a': <dynamic>[
            <String, dynamic>{'d': 4, 'c': 3},
          ],
        }),
      );

      expect(wire, '{"a":[{"c":3,"d":4}],"z":{"a":1,"b":2}}');
      expect(wire, isNot(contains('": ')));
      expect(wire, isNot(contains('", "')));
    });

    test('is deterministic regardless of insertion order', () {
      final first = <String, dynamic>{
        'b': 1,
        'a': <String, dynamic>{'y': 2, 'x': 3},
      };
      final second = <String, dynamic>{
        'a': <String, dynamic>{'x': 3, 'y': 2},
        'b': 1,
      };

      expect(TrustSignedCodec.encode(first), TrustSignedCodec.encode(second));
    });

    test('signing bytes prefix the domain and a newline', () {
      final bytes = TrustSignedCodec.signingBytes(
        TrustOperationDomain.ping,
        <String, dynamic>{'b': 2, 'a': 1},
      );

      expect(bytes, <int>[
        ...utf8.encode('DD-PING-v1'),
        0x0A,
        ...utf8.encode('{"a":1,"b":2}'),
      ]);
    });

    test('decode returns the parsed object', () {
      final result = TrustSignedCodec.decode(utf8.encode('{"a":1}'));

      expect(result, isA<Success<Map<String, dynamic>>>());
      expect(result.valueOrNull, <String, dynamic>{'a': 1});
    });

    test('decode rejects invalid utf8, invalid json and non-objects', () {
      expectInvalid(TrustSignedCodec.decode(const <int>[0xFF, 0xFE]));
      expectInvalid(TrustSignedCodec.decode(utf8.encode('{')));
      expectInvalid(TrustSignedCodec.decode(utf8.encode('[]')));
      expectInvalid(TrustSignedCodec.decode(utf8.encode('"text"')));
      expectInvalid(TrustSignedCodec.decode(utf8.encode('42')));
    });
  });

  group('payload round-trip', () {
    test('ping round-trips unsigned and signed', () {
      final unsigned = ping();
      expect(unsigned.toMap().containsKey('signature'), isFalse);
      expect(TrustPingPayload.fromMap(asJson(unsigned.toMap())), unsigned);

      final signed = ping(signature: fixedBytes(7, 64));
      final decoded = TrustPingPayload.fromMap(asJson(signed.toMap()));
      expect(decoded, signed);
      expect(decoded?.signature, signed.signature);
    });

    test('pong round-trips unsigned and signed', () {
      final unsigned = pong();
      expect(unsigned.toMap().containsKey('signature'), isFalse);
      expect(TrustPongPayload.fromMap(asJson(unsigned.toMap())), unsigned);

      final signed = pong(signature: fixedBytes(8, 64));
      final decoded = TrustPongPayload.fromMap(asJson(signed.toMap()));
      expect(decoded, signed);
      expect(decoded?.signature, signed.signature);
    });

    test('unpair round-trips unsigned and signed', () {
      final unsigned = unpair();
      expect(unsigned.toMap().containsKey('signature'), isFalse);
      expect(TrustUnpairPayload.fromMap(asJson(unsigned.toMap())), unsigned);

      final signed = unpair(signature: fixedBytes(9, 64));
      final decoded = TrustUnpairPayload.fromMap(asJson(signed.toMap()));
      expect(decoded, signed);
      expect(decoded?.signature, signed.signature);
    });

    test('wire keys are snake_case', () {
      expect(
        ping().toMap().keys,
        containsAll(<String>[
          'schema_version',
          'ping_id',
          'sender_device_id',
          'sender_name',
          'sender_nonce',
          'transport',
        ]),
      );
      expect(
        pong().toMap().keys,
        containsAll(<String>[
          'schema_version',
          'ping_id',
          'responder_device_id',
          'responder_name',
          'responder_nonce',
          'transport',
        ]),
      );
      expect(
        unpair().toMap().keys,
        containsAll(<String>[
          'schema_version',
          'unpair_id',
          'sender_device_id',
          'sender_name',
          'target_device_id',
          'sender_nonce',
        ]),
      );
    });

    test('signed ping survives wire encode/decode and verifies', () async {
      final keys = await crypto.generateKeyPair();
      final unsigned = ping();
      final signature = await crypto.sign(
        TrustSignedCodec.signingBytes(
          TrustOperationDomain.ping,
          unsigned.toUnsignedMap(),
        ),
        keys.privateKey,
      );
      final signed = unsigned.copyWith(signature: signature);

      final decodedMap = TrustSignedCodec.decode(
        TrustSignedCodec.encode(signed.toMap()),
      ).valueOrNull!;
      final decoded = TrustPingPayload.fromMap(decodedMap)!;

      expect(decoded, signed);
      expect(
        await crypto.verify(
          keys.publicKey,
          TrustSignedCodec.signingBytes(
            TrustOperationDomain.ping,
            decoded.toUnsignedMap(),
          ),
          decoded.signature!,
        ),
        isTrue,
      );
    });
  });

  group('signatures', () {
    test(
      'ping verifies with the public key and fails with one byte altered',
      () async {
        final keys = await crypto.generateKeyPair();
        final payload = ping();
        final bytes = TrustSignedCodec.signingBytes(
          TrustOperationDomain.ping,
          payload.toUnsignedMap(),
        );
        final signature = await crypto.sign(bytes, keys.privateKey);

        expect(await crypto.verify(keys.publicKey, bytes, signature), isTrue);

        final tampered = List<int>.from(bytes)..last ^= 0x01;
        expect(
          await crypto.verify(keys.publicKey, tampered, signature),
          isFalse,
        );
      },
    );

    test('domain separation rejects ping signatures as pong/unpair', () async {
      final keys = await crypto.generateKeyPair();
      final map = ping().toUnsignedMap();
      final signature = await crypto.sign(
        TrustSignedCodec.signingBytes(TrustOperationDomain.ping, map),
        keys.privateKey,
      );

      expect(
        await crypto.verify(
          keys.publicKey,
          TrustSignedCodec.signingBytes(TrustOperationDomain.pong, map),
          signature,
        ),
        isFalse,
      );
      expect(
        await crypto.verify(
          keys.publicKey,
          TrustSignedCodec.signingBytes(TrustOperationDomain.unpair, map),
          signature,
        ),
        isFalse,
      );
      expect(
        await crypto.verify(
          keys.publicKey,
          TrustSignedCodec.signingBytes(TrustOperationDomain.ping, map),
          signature,
        ),
        isTrue,
      );
    });
  });

  group('strict fromMap', () {
    test(
      'ping rejects wrong schema, empty ids, bad transport and bad lengths',
      () {
        final base = asJson(ping().toMap());

        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'schema_version': 2,
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'schema_version': '1',
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{...base, 'ping_id': ''}),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'sender_device_id': '',
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'transport': 'usb',
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'sender_name': null,
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'sender_nonce': base64Encode(fixedBytes(0, 31)),
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'sender_nonce': base64Encode(fixedBytes(0, 33)),
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'sender_nonce': '***',
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'signature': base64Encode(fixedBytes(1, 32)),
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{
            ...base,
            'signature': '***',
          }),
          isNull,
        );
        expect(
          TrustPingPayload.fromMap(<String, dynamic>{...base, 'signature': ''}),
          isNull,
        );
      },
    );

    test('ping accepts an empty sender name', () {
      final payload = TrustPingPayload(
        pingId: 'ping-1',
        senderDeviceId: 'sender-1',
        senderName: '',
        senderNonce: fixedBytes(0),
        transport: PairingTransport.http,
      );

      expect(TrustPingPayload.fromMap(asJson(payload.toMap())), payload);
    });

    test('pong rejects empty ids, bad transport and bad lengths', () {
      final base = asJson(pong().toMap());

      expect(
        TrustPongPayload.fromMap(<String, dynamic>{...base, 'ping_id': ''}),
        isNull,
      );
      expect(
        TrustPongPayload.fromMap(<String, dynamic>{
          ...base,
          'responder_device_id': '',
        }),
        isNull,
      );
      expect(
        TrustPongPayload.fromMap(<String, dynamic>{
          ...base,
          'transport': 'usb',
        }),
        isNull,
      );
      expect(
        TrustPongPayload.fromMap(<String, dynamic>{
          ...base,
          'responder_nonce': base64Encode(fixedBytes(0, 31)),
        }),
        isNull,
      );
      expect(
        TrustPongPayload.fromMap(<String, dynamic>{
          ...base,
          'signature': base64Encode(fixedBytes(1, 63)),
        }),
        isNull,
      );
      expect(
        TrustPongPayload.fromMap(<String, dynamic>{
          ...base,
          'signature': 'not-base64!',
        }),
        isNull,
      );
    });

    test('unpair rejects empty ids and bad lengths', () {
      final base = asJson(unpair().toMap());

      expect(
        TrustUnpairPayload.fromMap(<String, dynamic>{...base, 'unpair_id': ''}),
        isNull,
      );
      expect(
        TrustUnpairPayload.fromMap(<String, dynamic>{
          ...base,
          'sender_device_id': '',
        }),
        isNull,
      );
      expect(
        TrustUnpairPayload.fromMap(<String, dynamic>{
          ...base,
          'target_device_id': '',
        }),
        isNull,
      );
      expect(
        TrustUnpairPayload.fromMap(<String, dynamic>{
          ...base,
          'sender_nonce': base64Encode(fixedBytes(0, 31)),
        }),
        isNull,
      );
      expect(
        TrustUnpairPayload.fromMap(<String, dynamic>{
          ...base,
          'signature': base64Encode(fixedBytes(1, 63)),
        }),
        isNull,
      );
    });
  });

  group('toString redacts secrets', () {
    test('does not expose nonces or signatures', () {
      final pingPayload = ping(signature: fixedBytes(7, 64));
      final pongPayload = pong(signature: fixedBytes(8, 64));
      final unpairPayload = unpair(signature: fixedBytes(9, 64));

      final pingText = pingPayload.toString();
      expect(pingText, isNot(contains(base64Encode(pingPayload.senderNonce))));
      expect(pingText, isNot(contains(base64Encode(pingPayload.signature!))));
      expect(pingText, contains('signed: true'));

      final pongText = pongPayload.toString();
      expect(
        pongText,
        isNot(contains(base64Encode(pongPayload.responderNonce))),
      );
      expect(pongText, isNot(contains(base64Encode(pongPayload.signature!))));

      final unpairText = unpairPayload.toString();
      expect(
        unpairText,
        isNot(contains(base64Encode(unpairPayload.senderNonce))),
      );
      expect(
        unpairText,
        isNot(contains(base64Encode(unpairPayload.signature!))),
      );
    });
  });
}
