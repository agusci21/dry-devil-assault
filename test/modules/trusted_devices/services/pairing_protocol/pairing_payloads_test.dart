// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_signing_bytes.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';

void main() {
  const crypto = CryptoEngine();

  List<int> fixedBytes(int seed) =>
      List<int>.generate(32, (index) => (seed + index) % 256);

  final validDigest = List<String>.filled(64, 'a').join();

  final httpEndpoint = TrustedEndpoint(
    transport: PairingTransport.http,
    host: '192.0.2.10',
    port: 8765,
    priority: 1,
    lastOkAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  );

  const btEndpoint = TrustedEndpoint(
    transport: PairingTransport.bt,
    host: 'AA:BB:CC:DD:EE:FF',
    priority: 2,
  );

  PairingRequestPayload request({
    String pairingId = '11111111-2222-4333-8444-555555555555',
    PairingTransport transport = PairingTransport.http,
    List<int>? publicKey,
    List<int>? nonce,
    List<TrustedEndpoint>? endpoints,
    List<int>? signature,
  }) => PairingRequestPayload(
    pairingId: pairingId,
    transport: transport,
    initiatorDeviceId: 'initiator-1',
    initiatorName: 'Dry Devil A',
    initiatorPublicKey: publicKey ?? fixedBytes(0),
    initiatorNonce: nonce ?? fixedBytes(40),
    initiatorEndpoints:
        endpoints ?? <TrustedEndpoint>[httpEndpoint, btEndpoint],
    signature: signature,
  );

  PairingAcceptPayload accept({
    String pairingId = '11111111-2222-4333-8444-555555555555',
    PairingTransport transport = PairingTransport.http,
    List<int>? publicKey,
    List<int>? nonce,
    List<TrustedEndpoint>? endpoints,
    String? requestDigest,
    String sas = '123456',
    List<int>? signature,
  }) => PairingAcceptPayload(
    pairingId: pairingId,
    transport: transport,
    responderDeviceId: 'responder-1',
    responderName: 'Dry Devil B',
    responderPublicKey: publicKey ?? fixedBytes(80),
    responderNonce: nonce ?? fixedBytes(120),
    responderEndpoints:
        endpoints ?? <TrustedEndpoint>[httpEndpoint, btEndpoint],
    requestDigest: requestDigest ?? validDigest,
    sas: sas,
    signature: signature,
  );

  PairingConfirmPayload confirm({
    String pairingId = '11111111-2222-4333-8444-555555555555',
    PairingRole role = PairingRole.initiator,
    List<int>? signature,
  }) => PairingConfirmPayload(
    pairingId: pairingId,
    role: role,
    signature: signature ?? List<int>.filled(64, 7),
  );

  PairingTranscript transcript() => PairingTranscript(
    pairingId: '11111111-2222-4333-8444-555555555555',
    transport: PairingTransport.http,
    initiatorDeviceId: 'initiator-1',
    initiatorPublicKey: fixedBytes(0),
    initiatorNonce: fixedBytes(40),
    responderDeviceId: 'responder-1',
    responderPublicKey: fixedBytes(80),
    responderNonce: fixedBytes(120),
    sas: '123456',
  );

  void expectInvalid<T>(Result<T> result) {
    expect(result, isA<Failure<T>>());
    final error = result.errorOrNull;
    expect(error, isA<InvalidOperation>());
    expect(error?.code, PairingPayloadCodec.invalidCode);
  }

  Map<String, dynamic> requestJson([PairingRequestPayload? payload]) =>
      jsonDecode(
        utf8.decode(PairingPayloadCodec.encodeRequest(payload ?? request())),
      ) as Map<String, dynamic>;

  List<int> requestWith(String key, Object? value) {
    final json = requestJson();
    json[key] = value;
    return utf8.encode(jsonEncode(json));
  }

  List<int> requestWithEndpoint(Map<String, Object?> endpoint) {
    final json = requestJson();
    json['initiator_endpoints'] = <Map<String, Object?>>[endpoint];
    return utf8.encode(jsonEncode(json));
  }

  Map<String, dynamic> acceptJson([PairingAcceptPayload? payload]) =>
      jsonDecode(
        utf8.decode(PairingPayloadCodec.encodeAccept(payload ?? accept())),
      ) as Map<String, dynamic>;

  List<int> acceptWith(String key, Object? value) {
    final json = acceptJson();
    json[key] = value;
    return utf8.encode(jsonEncode(json));
  }

  List<int> acceptWithEndpoint(Map<String, Object?> endpoint) {
    final json = acceptJson();
    json['responder_endpoints'] = <Map<String, Object?>>[endpoint];
    return utf8.encode(jsonEncode(json));
  }

  Map<String, dynamic> confirmJson([PairingConfirmPayload? payload]) =>
      jsonDecode(
        utf8.decode(PairingPayloadCodec.encodeConfirm(payload ?? confirm())),
      ) as Map<String, dynamic>;

  List<int> confirmWith(String key, Object? value) {
    final json = confirmJson();
    json[key] = value;
    return utf8.encode(jsonEncode(json));
  }

  group('PairingRequestPayload', () {
    test('round-trips encode/decode', () {
      final original = request();

      final decoded = PairingPayloadCodec.decodeRequest(
        PairingPayloadCodec.encodeRequest(original),
      );

      expect(decoded, isA<Success<PairingRequestPayload>>());
      expect(decoded.valueOrNull, original);
    });

    test('encoding is deterministic and has sorted keys', () {
      final first = PairingPayloadCodec.encodeRequest(request());
      final second = PairingPayloadCodec.encodeRequest(request());

      expect(first, second);
      final wire = utf8.decode(first);
      expect(wire, isNot(contains('": ')));
      expect(wire, isNot(contains('", "')));

      final json = requestJson();
      final keys = json.keys.toList();
      expect(keys, List<String>.from(keys)..sort());

      final endpoints = json['initiator_endpoints'] as List<dynamic>;
      final endpointKeys = (endpoints.first as Map<String, dynamic>).keys
          .toList();
      expect(endpointKeys, List<String>.from(endpointKeys)..sort());
    });

    test('signing bytes omit the signature', () {
      final unsigned = request();
      final signed = unsigned.copyWith(signature: List<int>.filled(64, 9));

      expect(
        PairingPayloadCodec.requestSigningBytes(signed),
        PairingPayloadCodec.requestSigningBytes(unsigned),
      );
      expect(
        PairingPayloadCodec.requestSigningBytes(unsigned)
            .take(PairingDomain.request.wireName.length),
        utf8.encode(PairingDomain.request.wireName),
      );
      expect(
        PairingPayloadCodec.requestSigningBytes(
          unsigned,
        )[PairingDomain.request.wireName.length],
        0x0A,
      );
    });

    test('signed request verifies and tampering fails', () async {
      final keys = await crypto.generateKeyPair();
      final unsigned = request(publicKey: keys.publicKey);
      final signature = await crypto.sign(
        PairingPayloadCodec.requestSigningBytes(unsigned),
        keys.privateKey,
      );

      final decoded = PairingPayloadCodec.decodeRequest(
        PairingPayloadCodec.encodeRequest(
          unsigned.copyWith(signature: signature),
        ),
      ).valueOrNull!;

      expect(decoded.signature, hasLength(64));
      expect(
        await crypto.verify(
          keys.publicKey,
          PairingPayloadCodec.requestSigningBytes(decoded),
          decoded.signature!,
        ),
        isTrue,
      );

      final tampered = List<int>.from(
        PairingPayloadCodec.requestSigningBytes(decoded),
      )..last ^= 0xFF;
      expect(
        await crypto.verify(keys.publicKey, tampered, decoded.signature!),
        isFalse,
      );

      final alteredSignature = List<int>.from(decoded.signature!)
        ..first ^= 0xFF;
      expect(
        await crypto.verify(
          keys.publicKey,
          PairingPayloadCodec.requestSigningBytes(decoded),
          alteredSignature,
        ),
        isFalse,
      );
    });

    test('malformed or invalid request is rejected', () {
      expectInvalid(PairingPayloadCodec.decodeRequest(utf8.encode('{')));
      expectInvalid(PairingPayloadCodec.decodeRequest(utf8.encode('[]')));
      expectInvalid(PairingPayloadCodec.decodeRequest(const <int>[0xFF, 0xFE]));

      expectInvalid(
        PairingPayloadCodec.decodeRequest(requestWith('schema_version', 2)),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(requestWith('schema_version', '1')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(requestWith('transport', 'usb')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(requestWith('pairing_id', '')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith('initiator_device_id', ''),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(requestWith('initiator_name', '')),
      );
    });

    test('invalid key, nonce or signature bytes are rejected', () {
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith('initiator_public_key', '***'),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith(
            'initiator_public_key',
            base64Encode(List<int>.filled(31, 1)),
          ),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith(
            'initiator_public_key',
            base64Encode(List<int>.filled(33, 1)),
          ),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith('initiator_nonce', '***'),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith('initiator_nonce', base64Encode(List<int>.filled(31, 1))),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith('initiator_nonce', base64Encode(List<int>.filled(33, 1))),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(requestWith('signature', '***')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWith('signature', base64Encode(List<int>.filled(63, 1))),
        ),
      );
    });

    test('invalid endpoints are rejected', () {
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWithEndpoint(const <String, Object?>{
            'transport': 'http',
            'host': '192.0.2.10',
          }),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWithEndpoint(const <String, Object?>{
            'transport': 'bt',
            'host': 'AA:BB:CC:DD:EE:FF',
            'port': 8765,
          }),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeRequest(
          requestWithEndpoint(const <String, Object?>{
            'transport': 'http',
            'host': '',
            'port': 8765,
          }),
        ),
      );
    });
  });

  group('PairingAcceptPayload', () {
    test('round-trips encode/decode', () {
      final original = accept();

      final decoded = PairingPayloadCodec.decodeAccept(
        PairingPayloadCodec.encodeAccept(original),
      );

      expect(decoded, isA<Success<PairingAcceptPayload>>());
      expect(decoded.valueOrNull, original);
    });

    test('encoding is deterministic and has sorted keys', () {
      final first = PairingPayloadCodec.encodeAccept(accept());
      final second = PairingPayloadCodec.encodeAccept(accept());

      expect(first, second);
      final wire = utf8.decode(first);
      expect(wire, isNot(contains('": ')));
      expect(wire, isNot(contains('", "')));

      final json = acceptJson();
      final keys = json.keys.toList();
      expect(keys, List<String>.from(keys)..sort());
    });

    test('signing bytes omit the signature', () {
      final unsigned = accept();
      final signed = unsigned.copyWith(signature: List<int>.filled(64, 9));

      expect(
        PairingPayloadCodec.acceptSigningBytes(signed),
        PairingPayloadCodec.acceptSigningBytes(unsigned),
      );
      expect(
        PairingPayloadCodec.acceptSigningBytes(unsigned)
            .take(PairingDomain.accept.wireName.length),
        utf8.encode(PairingDomain.accept.wireName),
      );
    });

    test('signed accept verifies and changing digest fails', () async {
      final keys = await crypto.generateKeyPair();
      final unsigned = accept(publicKey: keys.publicKey);
      final signature = await crypto.sign(
        PairingPayloadCodec.acceptSigningBytes(unsigned),
        keys.privateKey,
      );

      final decoded = PairingPayloadCodec.decodeAccept(
        PairingPayloadCodec.encodeAccept(
          unsigned.copyWith(signature: signature),
        ),
      ).valueOrNull!;

      expect(
        await crypto.verify(
          keys.publicKey,
          PairingPayloadCodec.acceptSigningBytes(decoded),
          decoded.signature!,
        ),
        isTrue,
      );

      final otherDigest = accept(
        publicKey: keys.publicKey,
        requestDigest: List<String>.filled(64, 'b').join(),
        signature: decoded.signature,
      );
      expect(
        await crypto.verify(
          keys.publicKey,
          PairingPayloadCodec.acceptSigningBytes(otherDigest),
          decoded.signature!,
        ),
        isFalse,
      );
    });

    test('invalid SAS, digest and bytes are rejected', () {
      expectInvalid(
        PairingPayloadCodec.decodeAccept(acceptWith('sas', '12345')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(acceptWith('sas', '12345a')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(acceptWith('sas', '1234567')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(acceptWith('request_digest', 'abc')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(
          acceptWith('request_digest', List<String>.filled(64, 'z').join()),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(
          acceptWith('responder_public_key', '***'),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(
          acceptWith(
            'responder_public_key',
            base64Encode(List<int>.filled(31, 1)),
          ),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(acceptWith('responder_nonce', '***')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(
          acceptWith('responder_nonce', base64Encode(List<int>.filled(33, 1))),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(
          acceptWith('signature', base64Encode(List<int>.filled(63, 1))),
        ),
      );
      expectInvalid(
        PairingPayloadCodec.decodeAccept(
          acceptWithEndpoint(const <String, Object?>{
            'transport': 'bt',
            'host': 'AA:BB:CC:DD:EE:FF',
            'port': 1,
          }),
        ),
      );
    });
  });

  group('PairingConfirmPayload', () {
    test('round-trips and its transcript signature verifies', () async {
      final keys = await crypto.generateKeyPair();
      final subject = transcript();
      final message = PairingSigningBytes.forDomain(
        PairingDomain.confirm,
        subject,
      );
      final signature = await crypto.sign(message, keys.privateKey);
      final original = confirm(
        pairingId: subject.pairingId,
        signature: signature,
      );

      final decoded = PairingPayloadCodec.decodeConfirm(
        PairingPayloadCodec.encodeConfirm(original),
      );

      expect(decoded, isA<Success<PairingConfirmPayload>>());
      expect(decoded.valueOrNull, original);
      expect(
        await crypto.verify(
          keys.publicKey,
          message,
          decoded.valueOrNull!.signature,
        ),
        isTrue,
      );
    });

    test('encoding is deterministic and has sorted keys', () {
      final first = PairingPayloadCodec.encodeConfirm(confirm());
      final second = PairingPayloadCodec.encodeConfirm(confirm());

      expect(first, second);

      final keys = confirmJson().keys.toList();
      expect(keys, List<String>.from(keys)..sort());
    });

    test('malformed or invalid confirm is rejected', () {
      expectInvalid(PairingPayloadCodec.decodeConfirm(utf8.encode('{')));
      expectInvalid(PairingPayloadCodec.decodeConfirm(utf8.encode('[]')));
      expectInvalid(
        PairingPayloadCodec.decodeConfirm(confirmWith('schema_version', 2)),
      );
      expectInvalid(
        PairingPayloadCodec.decodeConfirm(confirmWith('pairing_id', '')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeConfirm(confirmWith('role', 'peer')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeConfirm(confirmWith('signature', '***')),
      );
      expectInvalid(
        PairingPayloadCodec.decodeConfirm(
          confirmWith('signature', base64Encode(List<int>.filled(63, 1))),
        ),
      );
    });
  });

  group('TrustedEndpoint', () {
    test('HTTP endpoint round-trips and omits no data', () {
      final decoded = TrustedEndpoint.fromMap(httpEndpoint.toMap());

      expect(decoded, isA<Success<TrustedEndpoint>>());
      expect(decoded.valueOrNull, httpEndpoint);
      expect(httpEndpoint.toMap()['last_ok_at'], isA<String>());
    });

    test('Bluetooth endpoint round-trips without a port', () {
      final decoded = TrustedEndpoint.fromMap(btEndpoint.toMap());

      expect(decoded, isA<Success<TrustedEndpoint>>());
      expect(decoded.valueOrNull, btEndpoint);
      expect(btEndpoint.toMap().containsKey('port'), isFalse);
      expect(btEndpoint.toMap().containsKey('last_ok_at'), isFalse);
    });

    test('invalid endpoints are rejected', () {
      void expectInvalidEndpoint(Result<TrustedEndpoint> result) {
        expect(result, isA<Failure<TrustedEndpoint>>());
        expect(result.errorOrNull, isA<InvalidOperation>());
        expect(result.errorOrNull?.code, TrustedEndpoint.invalidCode);
      }

      expectInvalidEndpoint(
        TrustedEndpoint.fromMap(const <String, Object?>{
          'transport': 'http',
          'host': '192.0.2.10',
        }),
      );
      expectInvalidEndpoint(
        TrustedEndpoint.fromMap(const <String, Object?>{
          'transport': 'http',
          'host': '192.0.2.10',
          'port': 0,
        }),
      );
      expectInvalidEndpoint(
        TrustedEndpoint.fromMap(const <String, Object?>{
          'transport': 'http',
          'host': '192.0.2.10',
          'port': 65536,
        }),
      );
      expectInvalidEndpoint(
        TrustedEndpoint.fromMap(const <String, Object?>{
          'transport': 'bt',
          'host': 'AA:BB:CC:DD:EE:FF',
          'port': 1,
        }),
      );
      expectInvalidEndpoint(
        TrustedEndpoint.fromMap(const <String, Object?>{
          'transport': 'http',
          'host': '',
          'port': 80,
        }),
      );
      expectInvalidEndpoint(
        TrustedEndpoint.fromMap(const <String, Object?>{
          'transport': 'usb',
          'host': '192.0.2.10',
          'port': 80,
        }),
      );
      expectInvalidEndpoint(
        TrustedEndpoint.fromMap(const <String, Object?>{
          'transport': 'http',
          'host': '192.0.2.10',
          'port': 80,
          'last_ok_at': 'not-a-date',
        }),
      );
    });
  });
}
