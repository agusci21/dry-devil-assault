// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/http_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/http_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_operation_domain.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_signed_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';

AppError _errorOf<T>(Result<T> result) {
  if (result is Failure<T>) return result.error;
  fail('expected Failure, got $result');
}

void main() {
  late CryptoEngine crypto;
  late HttpServer server;
  late TrustedEndpoint endpoint;
  late Uri baseUri;

  late PairingRequestPayload request;
  late PairingAcceptPayload accept;
  late PairingConfirmPayload confirm;
  late TrustPingPayload ping;
  late TrustPongPayload pong;
  late TrustUnpairPayload unpair;

  var confirmMode = 'confirm';

  void writeJson(HttpResponse response, int status, Object body) {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
  }

  Future<void> route(HttpRequest req, HttpResponse res, String body) async {
    final path = req.uri.path;

    if (path == '/trust/pairing/request') {
      res.statusCode = HttpStatus.ok;
      res.headers.contentType = ContentType.json;
      res.add(PairingPayloadCodec.encodeAccept(accept));
      return;
    }
    if (path == '/trust/pairing/confirm') {
      if (confirmMode == 'null') {
        writeJson(res, HttpStatus.ok, {'local_confirm': null});
      } else if (confirmMode == 'rejected') {
        writeJson(res, HttpStatus.conflict, {
          'error': {'code': 'pairing_rejected', 'message': 'no'},
        });
      } else {
        writeJson(res, HttpStatus.ok, {
          'local_confirm': base64Encode(
            PairingPayloadCodec.encodeConfirm(confirm),
          ),
        });
      }
      return;
    }
    if (path == '/trust/ping') {
      writeJson(res, HttpStatus.ok, pong.toMap());
      return;
    }
    if (path == '/trust/unpair') {
      writeJson(res, HttpStatus.ok, {'ok': true});
      return;
    }
    if (path == '/error') {
      writeJson(res, HttpStatus.conflict, {
        'error': {'code': 'pairing_rejected', 'message': 'no'},
      });
      return;
    }
    if (path == '/unauthorized') {
      res.statusCode = HttpStatus.unauthorized;
      return;
    }
    if (path == '/missing') {
      res.statusCode = HttpStatus.notFound;
      return;
    }
    if (path == '/boom') {
      writeJson(res, HttpStatus.internalServerError, {'detail': 'boom'});
      return;
    }
    if (path == '/invalid') {
      res.statusCode = HttpStatus.ok;
      res.headers.contentType = ContentType.json;
      res.write('not json');
      return;
    }
    if (path == '/echo') {
      final decoded = jsonDecode(body);
      writeJson(res, HttpStatus.ok, {
        ...(decoded as Map<String, dynamic>),
        'ok': true,
      });
      return;
    }
    if (path == '/query') {
      writeJson(res, HttpStatus.ok, {...req.uri.queryParameters});
      return;
    }
    if (path == '/del') {
      writeJson(res, HttpStatus.ok, {'method': req.method, 'ok': true});
      return;
    }
    if (path == '/bearer') {
      writeJson(res, HttpStatus.ok, {
        'authorization': req.headers.value(HttpHeaders.authorizationHeader),
      });
      return;
    }

    res.statusCode = HttpStatus.notFound;
  }

  Future<void> handle(HttpRequest req) async {
    final res = req.response;
    try {
      final body = await utf8.decoder.bind(req).join();
      await route(req, res, body);
    } on Object {
      try {
        res.statusCode = HttpStatus.internalServerError;
      } on Object {
        // La respuesta ya tenía headers enviados: nada que corregir.
      }
    } finally {
      try {
        await res.close();
      } on Object {
        // El cliente cerró la conexión; el test ya decidió su resultado.
      }
    }
  }

  setUpAll(() async {
    crypto = const CryptoEngine();

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');
    endpoint = TrustedEndpoint(
      transport: PairingTransport.http,
      host: '127.0.0.1',
      port: server.port,
    );

    final initiatorKeys = await crypto.generateKeyPair();
    final responderKeys = await crypto.generateKeyPair();

    final requestBase = PairingRequestPayload(
      pairingId: 'pair-1',
      transport: PairingTransport.http,
      initiatorDeviceId: 'dev-initiator',
      initiatorName: 'Initiator',
      initiatorPublicKey: initiatorKeys.publicKey,
      initiatorNonce: crypto.randomBytes(32),
      initiatorEndpoints: [endpoint],
    );
    request = requestBase.copyWith(
      signature: await crypto.sign(
        PairingPayloadCodec.requestSigningBytes(requestBase),
        initiatorKeys.privateKey,
      ),
    );

    final acceptBase = PairingAcceptPayload(
      pairingId: request.pairingId,
      transport: PairingTransport.http,
      responderDeviceId: 'dev-responder',
      responderName: 'Responder',
      responderPublicKey: responderKeys.publicKey,
      responderNonce: crypto.randomBytes(32),
      responderEndpoints: [endpoint],
      requestDigest: crypto.sha256Hex(
        PairingPayloadCodec.encodeRequest(request),
      ),
      sas: '123456',
    );
    accept = acceptBase.copyWith(
      signature: await crypto.sign(
        PairingPayloadCodec.acceptSigningBytes(acceptBase),
        responderKeys.privateKey,
      ),
    );

    confirm = PairingConfirmPayload(
      pairingId: request.pairingId,
      role: PairingRole.initiator,
      signature: await crypto.sign(
        utf8.encode('confirm'),
        initiatorKeys.privateKey,
      ),
    );

    final pingBase = TrustPingPayload(
      pingId: 'ping-1',
      senderDeviceId: 'dev-initiator',
      senderName: 'Initiator',
      senderNonce: crypto.randomBytes(32),
      transport: PairingTransport.http,
    );
    ping = pingBase.copyWith(
      signature: await crypto.sign(
        TrustSignedCodec.signingBytes(
          TrustOperationDomain.ping,
          pingBase.toUnsignedMap(),
        ),
        initiatorKeys.privateKey,
      ),
    );

    final pongBase = TrustPongPayload(
      pingId: ping.pingId,
      responderDeviceId: 'dev-responder',
      responderName: 'Responder',
      responderNonce: crypto.randomBytes(32),
      transport: PairingTransport.http,
    );
    pong = pongBase.copyWith(
      signature: await crypto.sign(
        TrustSignedCodec.signingBytes(
          TrustOperationDomain.pong,
          pongBase.toUnsignedMap(),
        ),
        responderKeys.privateKey,
      ),
    );

    final unpairBase = TrustUnpairPayload(
      unpairId: 'unpair-1',
      senderDeviceId: 'dev-initiator',
      senderName: 'Initiator',
      targetDeviceId: 'dev-responder',
      senderNonce: crypto.randomBytes(32),
    );
    unpair = unpairBase.copyWith(
      signature: await crypto.sign(
        TrustSignedCodec.signingBytes(
          TrustOperationDomain.unpair,
          unpairBase.toUnsignedMap(),
        ),
        initiatorKeys.privateKey,
      ),
    );

    server.listen(handle);
  });

  tearDown(() {
    confirmMode = 'confirm';
  });

  tearDownAll(() async {
    await server.close(force: true);
  });

  group('HttpPairingTransport', () {
    test('sendRequest decodes the real accept bytes', () async {
      final transport = HttpPairingTransport();
      final result = await transport.sendRequest(
        request: request,
        endpoint: endpoint,
      );

      expect(result, isA<Success<PairingAcceptPayload>>());
      final decoded = (result as Success<PairingAcceptPayload>).value;
      expect(decoded.pairingId, accept.pairingId);
      expect(decoded.responderDeviceId, accept.responderDeviceId);
      expect(decoded.sas, accept.sas);
      expect(decoded.requestDigest, accept.requestDigest);
      expect(decoded.signature, accept.signature);
    });

    test('sendConfirm decodes local_confirm', () async {
      final transport = HttpPairingTransport();
      final result = await transport.sendConfirm(
        confirm: confirm,
        endpoint: endpoint,
      );

      expect(result, isA<Success<PairingConfirmPayload?>>());
      final decoded = (result as Success<PairingConfirmPayload?>).value;
      expect(decoded, isNotNull);
      expect(decoded!.pairingId, confirm.pairingId);
      expect(decoded.role, confirm.role);
      expect(decoded.signature, confirm.signature);
    });

    test('sendConfirm returns null when the peer has not confirmed', () async {
      confirmMode = 'null';
      final transport = HttpPairingTransport();
      final result = await transport.sendConfirm(
        confirm: confirm,
        endpoint: endpoint,
      );

      expect(result, isA<Success<PairingConfirmPayload?>>());
      expect((result as Success<PairingConfirmPayload?>).value, isNull);
    });

    test('sendConfirm propagates a 409 pairing_rejected', () async {
      confirmMode = 'rejected';
      final transport = HttpPairingTransport();
      final result = await transport.sendConfirm(
        confirm: confirm,
        endpoint: endpoint,
      );

      final error = _errorOf(result);
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'pairing_rejected');
    });

    test('a Bluetooth endpoint is not supported yet', () async {
      final transport = HttpPairingTransport();
      final btEndpoint = TrustedEndpoint(
        transport: PairingTransport.bt,
        host: 'AA:BB:CC:DD:EE:FF',
      );

      final requestResult = await transport.sendRequest(
        request: request,
        endpoint: btEndpoint,
      );
      final confirmResult = await transport.sendConfirm(
        confirm: confirm,
        endpoint: btEndpoint,
      );

      expect(_errorOf(requestResult).code, 'pairing_transport_unsupported');
      expect(_errorOf(confirmResult).code, 'pairing_transport_unsupported');
    });
  });

  group('HttpTrustPeerClient', () {
    test('sendPing parses the signed pong', () async {
      final client = HttpTrustPeerClient();
      final result = await client.sendPing(endpoint: endpoint, ping: ping);

      expect(result, isA<Success<TrustPongPayload>>());
      final decoded = (result as Success<TrustPongPayload>).value;
      expect(decoded.pingId, pong.pingId);
      expect(decoded.responderDeviceId, pong.responderDeviceId);
      expect(decoded.signature, pong.signature);
    });

    test('sendUnpair acknowledges ok', () async {
      final client = HttpTrustPeerClient();
      final result = await client.sendUnpair(
        endpoint: endpoint,
        unpair: unpair,
      );

      expect(result, isA<Success<bool>>());
      expect((result as Success<bool>).value, isTrue);
    });

    test('a Bluetooth endpoint is not supported yet', () async {
      final client = HttpTrustPeerClient();
      final btEndpoint = TrustedEndpoint(
        transport: PairingTransport.bt,
        host: 'AA:BB:CC:DD:EE:FF',
      );

      final result = await client.sendPing(endpoint: btEndpoint, ping: ping);

      expect(_errorOf(result).code, 'trust_transport_unsupported');
    });
  });

  group('TrustHttpApi', () {
    test('getJson sends query params and bearer', () async {
      final api = TrustHttpApi();
      final result = await api.getJson(
        baseUri.replace(path: '/query'),
        query: {'limit': '5'},
        bearer: 'secret-token',
      );

      expect(result, isA<Success<Map<String, dynamic>>>());
      final json = (result as Success<Map<String, dynamic>>).value;
      expect(json['limit'], '5');
    });

    test('the bearer header reaches the server', () async {
      final api = TrustHttpApi();
      final result = await api.getJson(
        baseUri.replace(path: '/bearer'),
        bearer: 'secret-token',
      );

      expect(result, isA<Success<Map<String, dynamic>>>());
      final json = (result as Success<Map<String, dynamic>>).value;
      expect(json['authorization'], 'Bearer secret-token');
    });

    test('getJson works without bearer', () async {
      final api = TrustHttpApi();
      final result = await api.getJson(baseUri.replace(path: '/bearer'));

      expect(result, isA<Success<Map<String, dynamic>>>());
      final json = (result as Success<Map<String, dynamic>>).value;
      expect(json['authorization'], isNull);
    });

    test('postJson sends the object and parses the response', () async {
      final api = TrustHttpApi();
      final result = await api.postJson(baseUri.replace(path: '/echo'), {
        'ping_id': 'ping-1',
      }, bearer: 'secret-token');

      expect(result, isA<Success<Map<String, dynamic>>>());
      final json = (result as Success<Map<String, dynamic>>).value;
      expect(json['ping_id'], 'ping-1');
      expect(json['ok'], isTrue);
    });

    test('deleteJson parses the response', () async {
      final api = TrustHttpApi();
      final result = await api.deleteJson(baseUri.replace(path: '/del'));

      expect(result, isA<Success<Map<String, dynamic>>>());
      final json = (result as Success<Map<String, dynamic>>).value;
      expect(json['method'], 'DELETE');
      expect(json['ok'], isTrue);
    });

    test('an unreachable host is CouldNotExecute', () async {
      final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final deadPort = probe.port;
      await probe.close(force: true);

      final api = TrustHttpApi(timeout: const Duration(milliseconds: 500));
      final result = await api.getJson(
        Uri.parse('http://127.0.0.1:$deadPort/trust/ping'),
      );

      final error = _errorOf(result);
      expect(error, isA<CouldNotExecute>());
      expect(error.code, 'trust_http_unreachable');
    });

    test('an error envelope maps to InvalidOperation with its code', () async {
      final api = TrustHttpApi();
      final result = await api.postJson(
        baseUri.replace(path: '/error'),
        const {},
      );

      final error = _errorOf(result);
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'pairing_rejected');
    });

    test('401 without envelope is trust_unauthorized', () async {
      final api = TrustHttpApi();
      final result = await api.getJson(baseUri.replace(path: '/unauthorized'));

      expect(_errorOf(result).code, 'trust_unauthorized');
    });

    test('404 without body is NotFound', () async {
      final api = TrustHttpApi();
      final result = await api.getJson(baseUri.replace(path: '/missing'));

      final error = _errorOf(result);
      expect(error, isA<NotFound>());
      expect(error.code, 'trust_http_not_found');
    });

    test('another status maps to trust_http_status_<code>', () async {
      final api = TrustHttpApi();
      final result = await api.getJson(baseUri.replace(path: '/boom'));

      final error = _errorOf(result);
      expect(error, isA<CouldNotExecute>());
      expect(error.code, 'trust_http_status_500');
    });

    test('invalid JSON in a 2xx response is rejected', () async {
      final api = TrustHttpApi();
      final result = await api.getJson(baseUri.replace(path: '/invalid'));

      final error = _errorOf(result);
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'trust_http_invalid_response');
    });
  });
}
