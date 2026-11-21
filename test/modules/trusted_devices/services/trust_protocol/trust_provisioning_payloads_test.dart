// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';

void main() {
  List<int> fixedBytes(int seed, [int length = 32]) =>
      List<int>.generate(length, (index) => (seed + index) % 256);

  Map<String, dynamic> mutable(Map<String, dynamic> map) =>
      Map<String, dynamic>.from(map);

  TrustProvisioningRequestPayload buildRequest({List<int>? signature}) =>
      TrustProvisioningRequestPayload(
        provisioningId: '11111111-2222-4333-8444-555555555555',
        requesterDeviceId: 'requester-1',
        requesterName: 'Dry Devil A',
        kinds: const [ProvisioningKind.wifi, ProvisioningKind.bluetooth],
        requesterEphemeralPublicKey: fixedBytes(0),
        requesterNonce: fixedBytes(40),
        expiresAt: DateTime.utc(2026, 1, 1, 12),
        signature: signature,
      );

  TrustProvisioningResponsePayload buildAccepted({
    List<int>? signature,
    List<ProvisioningKind> providedKinds = const [
      ProvisioningKind.wifi,
      ProvisioningKind.bluetooth,
    ],
    List<ProvisioningKind> missingKinds = const [],
  }) => TrustProvisioningResponsePayload(
    provisioningId: '11111111-2222-4333-8444-555555555555',
    responderDeviceId: 'responder-1',
    responderName: 'Dry Devil B',
    requestDigest: fixedBytes(160),
    status: ProvisioningStatus.accepted,
    providedKinds: providedKinds,
    missingKinds: missingKinds,
    responderNonce: fixedBytes(200),
    responderEphemeralPublicKey: fixedBytes(240),
    ciphertext: fixedBytes(300, 24),
    ciphertextNonce: fixedBytes(340, 12),
    ciphertextMac: fixedBytes(380, 16),
    signature: signature,
  );

  TrustProvisioningResponsePayload buildRejected() =>
      TrustProvisioningResponsePayload(
        provisioningId: '11111111-2222-4333-8444-555555555555',
        responderDeviceId: 'responder-1',
        responderName: 'Dry Devil B',
        requestDigest: fixedBytes(160),
        status: ProvisioningStatus.rejected,
        providedKinds: const [],
        missingKinds: const [ProvisioningKind.wifi, ProvisioningKind.bluetooth],
        responderNonce: fixedBytes(200),
      );

  group('TrustOperationDomain', () {
    test('registra los dominios de aprovisionamiento', () {
      expect(
        TrustOperationDomain.provisioningRequest.wireName,
        'DD-PROVISION-REQ-v1',
      );
      expect(
        TrustOperationDomain.provisioningResponse.wireName,
        'DD-PROVISION-RES-v1',
      );
    });
  });

  group('ProvisioningKind', () {
    test('mapea wire names y tolera desconocidos', () {
      expect(ProvisioningKind.wifi.wireName, 'wifi');
      expect(ProvisioningKind.bluetooth.wireName, 'bt');
      expect(ProvisioningKind.tryParse('wifi'), ProvisioningKind.wifi);
      expect(ProvisioningKind.tryParse('bt'), ProvisioningKind.bluetooth);
      expect(ProvisioningKind.tryParse('eth'), isNull);
    });
  });

  group('ProvisioningStatus', () {
    test('mapea wire names y tolera desconocidos', () {
      expect(ProvisioningStatus.accepted.wireName, 'accepted');
      expect(ProvisioningStatus.rejected.wireName, 'rejected');
      expect(
        ProvisioningStatus.tryParse('accepted'),
        ProvisioningStatus.accepted,
      );
      expect(
        ProvisioningStatus.tryParse('rejected'),
        ProvisioningStatus.rejected,
      );
      expect(ProvisioningStatus.tryParse('pending'), isNull);
    });
  });

  group('TrustProvisioningRequestPayload', () {
    test('round-trip sin firma', () {
      final request = buildRequest();
      final parsed = TrustProvisioningRequestPayload.fromMap(request.toMap());

      expect(parsed, request);
      expect(parsed?.signature, isNull);
      expect(parsed?.kinds, [
        ProvisioningKind.wifi,
        ProvisioningKind.bluetooth,
      ]);
    });

    test('round-trip con firma', () {
      final request = buildRequest(signature: fixedBytes(400, 64));
      final parsed = TrustProvisioningRequestPayload.fromMap(request.toMap());

      expect(parsed, request);
      expect(parsed!.signature, hasLength(64));
    });

    test('forma canónica snake_case', () {
      final request = buildRequest();
      final unsigned = request.toUnsignedMap();

      expect(unsigned.length, 8);
      expect(unsigned['schema_version'], 1);
      expect(unsigned['provisioning_id'], request.provisioningId);
      expect(unsigned['requester_device_id'], 'requester-1');
      expect(unsigned['requester_name'], 'Dry Devil A');
      expect(unsigned['kinds'], ['wifi', 'bt']);
      expect(unsigned['requester_ephemeral_public_key'], isA<String>());
      expect(unsigned['requester_nonce'], isA<String>());
      expect(unsigned['expires_at'], '2026-01-01T12:00:00.000Z');
      expect(unsigned.containsKey('signature'), isFalse);
    });

    test('signature es opcional en toMap', () {
      final unsigned = buildRequest().toMap();
      expect(unsigned.containsKey('signature'), isFalse);

      final signed = buildRequest(signature: fixedBytes(400, 64)).toMap();
      expect(base64Decode(signed['signature'] as String), hasLength(64));
    });

    test('expone maxLifetime de 120 segundos', () {
      expect(
        TrustProvisioningRequestPayload.maxLifetime,
        const Duration(seconds: 120),
      );
    });

    test('las listas son inmutables', () {
      final request = buildRequest();
      expect(
        () => request.kinds.add(ProvisioningKind.wifi),
        throwsUnsupportedError,
      );
      expect(() => request.requesterNonce.add(0), throwsUnsupportedError);
    });

    test('copyWith reemplaza solo la firma', () {
      final request = buildRequest();
      final signed = request.copyWith(signature: fixedBytes(400, 64));

      expect(signed.signature, hasLength(64));
      expect(signed.provisioningId, request.provisioningId);
      expect(signed.requesterNonce, request.requesterNonce);
    });

    test('rechaza anomalías en fromMap', () {
      final valid = buildRequest().toMap();

      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['schema_version'] = 2,
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['kinds'] = <String>['wifi', 'wifi'],
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['kinds'] = <String>[],
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['kinds'] = <String>['wifi', 'eth'],
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['requester_nonce'] = '%%%no-base64%%%',
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['requester_nonce'] = base64Encode(fixedBytes(0, 31)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)
            ..['requester_ephemeral_public_key'] = base64Encode(
              fixedBytes(0, 31),
            ),
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['expires_at'] = 'no-es-fecha',
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['expires_at'] = 1234,
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['provisioning_id'] = '',
        ),
        isNull,
      );
      expect(
        TrustProvisioningRequestPayload.fromMap(
          mutable(valid)..['signature'] = base64Encode(fixedBytes(0, 63)),
        ),
        isNull,
      );
    });

    test('normaliza expiresAt a UTC', () {
      final request = buildRequest();
      expect(request.expiresAt.isUtc, isTrue);
      expect(
        TrustProvisioningRequestPayload.fromMap(request.toMap())!.expiresAt,
        request.expiresAt,
      );
    });

    test('toString no expone claves ni nonces', () {
      final text = buildRequest().toString();
      expect(text, contains('requester-1'));
      expect(text, contains('wifi,bt'));
      expect(text, isNot(contains(base64Encode(fixedBytes(40)))));
      expect(text, isNot(contains(base64Encode(fixedBytes(0)))));
    });
  });

  group('TrustProvisioningResponsePayload accepted', () {
    test('round-trip con ciphertext', () {
      final response = buildAccepted();
      final parsed = TrustProvisioningResponsePayload.fromMap(response.toMap());

      expect(parsed, response);
      expect(parsed?.ciphertext, hasLength(24));
      expect(parsed?.ciphertextNonce, hasLength(12));
      expect(parsed?.ciphertextMac, hasLength(16));
      expect(parsed?.responderEphemeralPublicKey, hasLength(32));
    });

    test('round-trip con firma', () {
      final response = buildAccepted(signature: fixedBytes(420, 64));
      final parsed = TrustProvisioningResponsePayload.fromMap(response.toMap());

      expect(parsed, response);
      expect(parsed!.signature, hasLength(64));
    });

    test('aadMap es estable y no incluye sobre ni firma', () {
      final response = buildAccepted(signature: fixedBytes(420, 64));
      final aad = response.aadMap();

      expect(aad.keys.toSet(), {
        'schema_version',
        'provisioning_id',
        'responder_device_id',
        'responder_name',
        'request_digest',
        'status',
        'provided_kinds',
        'missing_kinds',
        'responder_nonce',
        'responder_ephemeral_public_key',
      });
      expect(aad.containsKey('ciphertext'), isFalse);
      expect(aad.containsKey('ciphertext_nonce'), isFalse);
      expect(aad.containsKey('ciphertext_mac'), isFalse);
      expect(aad.containsKey('signature'), isFalse);
      expect(aad['status'], 'accepted');
      expect(aad['kinds'], isNull);
      expect(aad['provided_kinds'], ['wifi', 'bt']);
      expect(aad['missing_kinds'], isEmpty);
      expect(
        TrustSignedCodec.encode(aad),
        TrustSignedCodec.encode(response.aadMap()),
      );

      final parsed = TrustProvisioningResponsePayload.fromMap(response.toMap());
      expect(parsed!.aadMap(), aad);
    });

    test('permite provided parcial y missing disjunta', () {
      final response = buildAccepted(
        providedKinds: const [ProvisioningKind.wifi],
        missingKinds: const [ProvisioningKind.bluetooth],
      );
      final parsed = TrustProvisioningResponsePayload.fromMap(response.toMap());

      expect(parsed, response);
      expect(parsed?.providedKinds, [ProvisioningKind.wifi]);
      expect(parsed?.missingKinds, [ProvisioningKind.bluetooth]);
    });

    test('rechaza envelope incompleto o inválido', () {
      final valid = buildAccepted().toMap();

      for (final key in [
        'responder_ephemeral_public_key',
        'ciphertext',
        'ciphertext_nonce',
        'ciphertext_mac',
      ]) {
        expect(
          TrustProvisioningResponsePayload.fromMap(mutable(valid)..remove(key)),
          isNull,
          reason: 'falta $key',
        );
      }

      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)
            ..['ciphertext_nonce'] = base64Encode(fixedBytes(0, 11)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['ciphertext_mac'] = base64Encode(fixedBytes(0, 15)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['ciphertext'] = '%%%no-base64%%%',
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['provided_kinds'] = <String>[],
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)
            ..['provided_kinds'] = <String>['wifi']
            ..['missing_kinds'] = <String>['wifi'],
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['request_digest'] = base64Encode(fixedBytes(0, 31)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['status'] = 'pending',
        ),
        isNull,
      );
    });

    test('toString no expone ciphertext ni claves', () {
      final response = buildAccepted();
      final text = response.toString();

      expect(text, contains('responder-1'));
      expect(text, contains('accepted'));
      expect(text, isNot(contains(base64Encode(response.ciphertext!))));
      expect(
        text,
        isNot(contains(base64Encode(response.responderEphemeralPublicKey!))),
      );
      expect(text, isNot(contains(base64Encode(response.responderNonce))));
    });
  });

  group('TrustProvisioningResponsePayload rejected', () {
    test('round-trip sin envelope', () {
      final response = buildRejected();
      final parsed = TrustProvisioningResponsePayload.fromMap(response.toMap());

      expect(parsed, response);
      expect(parsed?.providedKinds, isEmpty);
      expect(parsed?.missingKinds, [
        ProvisioningKind.wifi,
        ProvisioningKind.bluetooth,
      ]);
      expect(parsed?.responderEphemeralPublicKey, isNull);
      expect(parsed?.ciphertext, isNull);
      expect(parsed?.ciphertextNonce, isNull);
      expect(parsed?.ciphertextMac, isNull);
    });

    test('toMap y aadMap omiten el envelope', () {
      final map = buildRejected().toMap();

      expect(map.containsKey('responder_ephemeral_public_key'), isFalse);
      expect(map.containsKey('ciphertext'), isFalse);
      expect(map.containsKey('ciphertext_nonce'), isFalse);
      expect(map.containsKey('ciphertext_mac'), isFalse);
    });

    test('rechaza envelope presente o provided no vacía', () {
      final valid = buildRejected().toMap();

      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)
            ..['responder_ephemeral_public_key'] = base64Encode(fixedBytes(0)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['ciphertext'] = base64Encode(fixedBytes(0, 8)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)
            ..['ciphertext_nonce'] = base64Encode(fixedBytes(0, 12)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['ciphertext_mac'] = base64Encode(fixedBytes(0, 16)),
        ),
        isNull,
      );
      expect(
        TrustProvisioningResponsePayload.fromMap(
          mutable(valid)..['provided_kinds'] = <String>['wifi'],
        ),
        isNull,
      );
    });
  });
}
