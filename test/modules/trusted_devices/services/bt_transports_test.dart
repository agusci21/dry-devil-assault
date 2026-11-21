// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/i_bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/bt_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/pairing_transport_router.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/bt_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/trust_peer_client_router.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';

const String _mac = 'AA:BB:CC:DD:EE:FF';

TrustedEndpoint _btEndpoint([String mac = _mac]) =>
    TrustedEndpoint(transport: PairingTransport.bt, host: mac);

TrustedEndpoint _httpEndpoint() => const TrustedEndpoint(
  transport: PairingTransport.http,
  host: '127.0.0.1',
  port: 8768,
);

PairingRequestPayload _request() => PairingRequestPayload(
  pairingId: 'pairing-1',
  transport: PairingTransport.bt,
  initiatorDeviceId: 'device-a',
  initiatorName: 'Equipo A',
  initiatorPublicKey: List<int>.filled(32, 1),
  initiatorNonce: List<int>.filled(32, 2),
  initiatorEndpoints: <TrustedEndpoint>[_btEndpoint()],
  signature: List<int>.filled(64, 3),
);

PairingAcceptPayload _accept({String responderName = 'Equipo B'}) =>
    PairingAcceptPayload(
      pairingId: 'pairing-1',
      transport: PairingTransport.bt,
      responderDeviceId: 'device-b',
      responderName: responderName,
      responderPublicKey: List<int>.filled(32, 4),
      responderNonce: List<int>.filled(32, 5),
      responderEndpoints: <TrustedEndpoint>[_btEndpoint()],
      requestDigest: List<String>.filled(64, 'a').join(),
      sas: '123456',
      signature: List<int>.filled(64, 6),
    );

PairingConfirmPayload _confirm({
  PairingRole role = PairingRole.responder,
  int seed = 7,
}) => PairingConfirmPayload(
  pairingId: 'pairing-1',
  role: role,
  signature: List<int>.filled(64, seed),
);

TrustPingPayload _ping() => TrustPingPayload(
  pingId: 'ping-1',
  senderDeviceId: 'device-a',
  senderName: 'Equipo A',
  senderNonce: List<int>.filled(32, 8),
  transport: PairingTransport.bt,
  signature: List<int>.filled(64, 9),
);

TrustPongPayload _pong() => TrustPongPayload(
  pingId: 'ping-1',
  responderDeviceId: 'device-b',
  responderName: 'Equipo B',
  responderNonce: List<int>.filled(32, 10),
  transport: PairingTransport.bt,
  signature: List<int>.filled(64, 11),
);

TrustUnpairPayload _unpair() => TrustUnpairPayload(
  unpairId: 'unpair-1',
  senderDeviceId: 'device-a',
  senderName: 'Equipo A',
  targetDeviceId: 'device-b',
  senderNonce: List<int>.filled(32, 12),
  signature: List<int>.filled(64, 13),
);

typedef _BtReply = Result<BtTrustResponse> Function(
  String path,
  List<int> body,
);

/// Canal fake: captura el wire y devuelve una respuesta canónica. No arranca
/// procesos, ni Bluetooth, ni el puente.
final class _FakeBtChannel implements IBtTrustChannel {
  _FakeBtChannel(this.onPost);

  final _BtReply onPost;
  final List<({String mac, String path, List<int> body})> calls =
      <({String mac, String path, List<int> body})>[];

  @override
  Future<Result<BtTrustResponse>> post({
    required String mac,
    required String path,
    required List<int> body,
  }) async {
    calls.add((mac: mac, path: path, body: List<int>.unmodifiable(body)));
    return onPost(path, body);
  }
}

Result<BtTrustResponse> _jsonResponse(Map<String, dynamic>? json) => Success(
  BtTrustResponse(
    statusCode: 200,
    bodyBytes: json == null ? const <int>[] : utf8.encode(jsonEncode(json)),
    json: json,
  ),
);

final class _FakePairingTransport implements IPairingTransport {
  _FakePairingTransport(this.label);

  final String label;
  final List<String> calls = <String>[];

  @override
  Future<Result<PairingAcceptPayload>> sendRequest({
    required PairingRequestPayload request,
    required TrustedEndpoint endpoint,
  }) async {
    calls.add('request');
    return Success(_accept(responderName: label));
  }

  @override
  Future<Result<PairingConfirmPayload?>> sendConfirm({
    required PairingConfirmPayload confirm,
    required TrustedEndpoint endpoint,
  }) async {
    calls.add('confirm');
    return Success<PairingConfirmPayload?>(_confirm(seed: 20));
  }
}

final class _FakeTrustPeerClient implements ITrustPeerClient {
  _FakeTrustPeerClient(this.label);

  final String label;
  final List<String> calls = <String>[];

  @override
  Future<Result<TrustPongPayload>> sendPing({
    required TrustedEndpoint endpoint,
    required TrustPingPayload ping,
  }) async {
    calls.add('ping');
    return Success(_pong());
  }

  @override
  Future<Result<bool>> sendUnpair({
    required TrustedEndpoint endpoint,
    required TrustUnpairPayload unpair,
  }) async {
    calls.add('unpair');
    return const Success(true);
  }
}

void main() {
  group('BtPairingTransport.sendRequest', () {
    test('usa MAC y path BT y decodifica la aceptación', () async {
      final accept = _accept();
      final channel = _FakeBtChannel(
        (_, _) => Success(
          BtTrustResponse(
            statusCode: 200,
            bodyBytes: PairingPayloadCodec.encodeAccept(accept),
          ),
        ),
      );
      final transport = BtPairingTransport(channel: channel);
      final request = _request();

      final result = await transport.sendRequest(
        request: request,
        endpoint: _btEndpoint(),
      );

      expect(result, isA<Success<PairingAcceptPayload>>());
      final value = (result as Success<PairingAcceptPayload>).value;
      expect(value.pairingId, accept.pairingId);
      expect(value.sas, accept.sas);
      expect(value.signature, accept.signature);
      expect(channel.calls, hasLength(1));
      expect(channel.calls.single.mac, _mac);
      expect(channel.calls.single.path, '/trust/pairing/request');
      expect(
        channel.calls.single.body,
        PairingPayloadCodec.encodeRequest(request),
      );
    });

    test('un endpoint HTTP no se envía por Bluetooth', () async {
      final channel = _FakeBtChannel((_, _) => _jsonResponse(null));
      final transport = BtPairingTransport(channel: channel);

      final result = await transport.sendRequest(
        request: _request(),
        endpoint: _httpEndpoint(),
      );

      expect(result, isA<Failure<PairingAcceptPayload>>());
      expect(
        (result as Failure<PairingAcceptPayload>).error,
        isA<CouldNotExecute>(),
      );
      expect(result.errorOrNull?.code, 'pairing_transport_unsupported');
      expect(channel.calls, isEmpty);
    });

    test('propaga el fallo del canal', () async {
      final channel = _FakeBtChannel(
        (_, _) => const Failure<BtTrustResponse>(
          CouldNotExecute(BtTrustChannel.timeoutCode),
        ),
      );
      final transport = BtPairingTransport(channel: channel);

      final result = await transport.sendRequest(
        request: _request(),
        endpoint: _btEndpoint(),
      );

      expect(result, isA<Failure<PairingAcceptPayload>>());
      expect(result.errorOrNull?.code, BtTrustChannel.timeoutCode);
    });
  });

  group('BtPairingTransport.sendConfirm', () {
    test('decodifica local_confirm base64 del peer', () async {
      final peerConfirm = _confirm(seed: 14);
      final json = <String, dynamic>{
        'local_confirm': base64Encode(
          PairingPayloadCodec.encodeConfirm(peerConfirm),
        ),
      };
      final channel = _FakeBtChannel((_, _) => _jsonResponse(json));
      final transport = BtPairingTransport(channel: channel);
      final confirm = _confirm(seed: 15);

      final result = await transport.sendConfirm(
        confirm: confirm,
        endpoint: _btEndpoint(),
      );

      expect(result, isA<Success<PairingConfirmPayload?>>());
      final value = (result as Success<PairingConfirmPayload?>).value;
      expect(value, isNotNull);
      expect(value!.pairingId, peerConfirm.pairingId);
      expect(value.role, peerConfirm.role);
      expect(value.signature, peerConfirm.signature);
      expect(channel.calls.single.mac, _mac);
      expect(channel.calls.single.path, '/trust/pairing/confirm');
      expect(
        channel.calls.single.body,
        PairingPayloadCodec.encodeConfirm(confirm),
      );
    });

    test('sin local_confirm devuelve Success(null)', () async {
      final channel = _FakeBtChannel((_, _) => _jsonResponse(null));
      final transport = BtPairingTransport(channel: channel);

      final result = await transport.sendConfirm(
        confirm: _confirm(),
        endpoint: _btEndpoint(),
      );

      expect(result, isA<Success<PairingConfirmPayload?>>());
      expect((result as Success<PairingConfirmPayload?>).value, isNull);
    });

    test('local_confirm inválido devuelve pairing_payload_invalid', () async {
      final channel = _FakeBtChannel(
        (_, _) =>
            _jsonResponse(<String, dynamic>{'local_confirm': 'no-base64'}),
      );
      final transport = BtPairingTransport(channel: channel);

      final result = await transport.sendConfirm(
        confirm: _confirm(),
        endpoint: _btEndpoint(),
      );

      expect(result, isA<Failure<PairingConfirmPayload?>>());
      expect(
        (result as Failure<PairingConfirmPayload?>).error.code,
        'pairing_payload_invalid',
      );
    });

    test('un 409 pairing_rejected se propaga tal cual', () async {
      final channel = _FakeBtChannel(
        (_, _) => const Failure<BtTrustResponse>(
          InvalidOperation('pairing_rejected'),
        ),
      );
      final transport = BtPairingTransport(channel: channel);

      final result = await transport.sendConfirm(
        confirm: _confirm(),
        endpoint: _btEndpoint(),
      );

      expect(result, isA<Failure<PairingConfirmPayload?>>());
      expect(
        (result as Failure<PairingConfirmPayload?>).error,
        isA<InvalidOperation>(),
      );
      expect(result.errorOrNull?.code, 'pairing_rejected');
    });
  });

  group('BtTrustPeerClient', () {
    test('sendPing usa MAC, path y decodifica el pong', () async {
      final pong = _pong();
      final channel = _FakeBtChannel((_, _) => _jsonResponse(pong.toMap()));
      final client = BtTrustPeerClient(channel: channel);
      final ping = _ping();

      final result = await client.sendPing(endpoint: _btEndpoint(), ping: ping);

      expect(result, isA<Success<TrustPongPayload>>());
      final value = (result as Success<TrustPongPayload>).value;
      expect(value.pingId, pong.pingId);
      expect(value.responderDeviceId, pong.responderDeviceId);
      expect(value.signature, pong.signature);
      expect(channel.calls.single.mac, _mac);
      expect(channel.calls.single.path, '/trust/ping');
      expect(channel.calls.single.body, TrustSignedCodec.encode(ping.toMap()));
    });

    test('sendPing con json inválido devuelve trusted_pong_invalid', () async {
      final channel = _FakeBtChannel(
        (_, _) => _jsonResponse(<String, dynamic>{'ping_id': 'x'}),
      );
      final client = BtTrustPeerClient(channel: channel);

      final result = await client.sendPing(
        endpoint: _btEndpoint(),
        ping: _ping(),
      );

      expect(result, isA<Failure<TrustPongPayload>>());
      expect(result.errorOrNull?.code, 'trusted_pong_invalid');
    });

    test('sendUnpair con ok true devuelve Success(true)', () async {
      final channel = _FakeBtChannel(
        (_, _) => _jsonResponse(<String, dynamic>{'ok': true}),
      );
      final client = BtTrustPeerClient(channel: channel);
      final unpair = _unpair();

      final result = await client.sendUnpair(
        endpoint: _btEndpoint(),
        unpair: unpair,
      );

      expect(result, isA<Success<bool>>());
      expect((result as Success<bool>).value, isTrue);
      expect(channel.calls.single.mac, _mac);
      expect(channel.calls.single.path, '/trust/unpair');
      expect(
        channel.calls.single.body,
        TrustSignedCodec.encode(unpair.toMap()),
      );
    });

    test('sendUnpair sin ok devuelve trusted_unpair_rejected', () async {
      final channel = _FakeBtChannel(
        (_, _) => _jsonResponse(<String, dynamic>{'ok': false}),
      );
      final client = BtTrustPeerClient(channel: channel);

      final result = await client.sendUnpair(
        endpoint: _btEndpoint(),
        unpair: _unpair(),
      );

      expect(result, isA<Failure<bool>>());
      expect(result.errorOrNull?.code, 'trusted_unpair_rejected');
    });

    test('un endpoint HTTP devuelve trust_transport_unsupported', () async {
      final channel = _FakeBtChannel((_, _) => _jsonResponse(_pong().toMap()));
      final client = BtTrustPeerClient(channel: channel);

      final result = await client.sendPing(
        endpoint: _httpEndpoint(),
        ping: _ping(),
      );

      expect(result, isA<Failure<TrustPongPayload>>());
      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull?.code, 'trust_transport_unsupported');
      expect(channel.calls, isEmpty);
    });
  });

  group('routers', () {
    test(
      'PairingTransportRouter despacha request y confirm por transporte',
      () async {
        final http = _FakePairingTransport('http');
        final bt = _FakePairingTransport('bt');
        final router = PairingTransportRouter(http: http, bt: bt);

        final httpRequest = await router.sendRequest(
          request: _request(),
          endpoint: _httpEndpoint(),
        );
        final btRequest = await router.sendRequest(
          request: _request(),
          endpoint: _btEndpoint(),
        );
        final btConfirm = await router.sendConfirm(
          confirm: _confirm(),
          endpoint: _btEndpoint(),
        );

        expect(
          (httpRequest as Success<PairingAcceptPayload>).value.responderName,
          'http',
        );
        expect(
          (btRequest as Success<PairingAcceptPayload>).value.responderName,
          'bt',
        );
        expect(btConfirm, isA<Success<PairingConfirmPayload?>>());
        expect(http.calls, <String>['request']);
        expect(bt.calls, <String>['request', 'confirm']);
      },
    );

    test(
      'TrustPeerClientRouter despacha ping y unpair por transporte',
      () async {
        final http = _FakeTrustPeerClient('http');
        final bt = _FakeTrustPeerClient('bt');
        final router = TrustPeerClientRouter(http: http, bt: bt);

        final httpPing = await router.sendPing(
          endpoint: _httpEndpoint(),
          ping: _ping(),
        );
        final btPing = await router.sendPing(
          endpoint: _btEndpoint(),
          ping: _ping(),
        );
        final btUnpair = await router.sendUnpair(
          endpoint: _btEndpoint(),
          unpair: _unpair(),
        );

        expect(httpPing, isA<Success<TrustPongPayload>>());
        expect(btPing, isA<Success<TrustPongPayload>>());
        expect(btUnpair, isA<Success<bool>>());
        expect(http.calls, <String>['ping']);
        expect(bt.calls, <String>['ping', 'unpair']);
      },
    );
  });
}
