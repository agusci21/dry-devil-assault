// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';

/// Token válido del store: 43 caracteres en el alfabeto permitido.
final String validToken = 'test-token-${List<String>.filled(32, 'A').join()}';

/// Token válido distinto: el server lo rechaza con 401.
final String otherToken = 'other-token-${List<String>.filled(32, 'B').join()}';

final String hexA = List<String>.filled(64, 'a').join();
final String hexB = List<String>.filled(64, 'b').join();

AppError _errorOf<T>(Result<T> result) {
  if (result is Failure<T>) return result.error;
  fail('se esperaba Failure, se obtuvo $result');
}

Future<void> _writeTokenFile(Directory root, String token) async {
  final file = File(
    '${root.path}${Platform.pathSeparator}${TrustAdminTokenStore.fileName}',
  );
  await file.writeAsString(token);
  final chmod = await Process.run('chmod', <String>['600', file.path]);
  if (chmod.exitCode != 0) {
    throw StateError('chmod 0600 falló para ${file.path}: ${chmod.stderr}');
  }
}

void main() {
  late Directory tempDir;
  late Directory goodRoot;
  late Directory otherRoot;
  late Directory badRoot;
  late HttpServer server;
  late Uri baseUri;
  late TrustAdminTokenStore adminTokens;
  late TrustedDevicesClient client;

  late Map<String, dynamic> identityMap;
  late Map<String, dynamic> deviceMap;
  late Map<String, dynamic> sessionMap;
  late Map<String, dynamic> eventMap;

  String? healthAuth;
  bool corruptJson = false;
  bool badList = false;
  String? lastStatusQuery;
  Map<String, dynamic>? lastStartBody;
  Map<String, dynamic>? lastRefreshBody;
  Map<String, dynamic>? lastConfirmBody;
  Map<String, dynamic>? lastPingBody;
  String? lastDeleteId;
  Map<String, String> lastEventsQuery = const <String, String>{};

  Future<void> sendJson(
    HttpResponse response,
    Object? body, {
    int status = HttpStatus.ok,
  }) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    if (body != null) response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> handle(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.path;
    final body = await utf8.decoder.bind(request).join();

    final auth = request.headers.value(HttpHeaders.authorizationHeader);
    if (path == '/trust/health') {
      healthAuth = auth;
    } else if (auth != 'Bearer $validToken') {
      await sendJson(response, null, status: HttpStatus.unauthorized);
      return;
    }

    if (corruptJson) {
      response.statusCode = HttpStatus.ok;
      response.headers.contentType = ContentType.json;
      response.write('esto no es json');
      await response.close();
      return;
    }

    if (request.method == 'DELETE' && path.startsWith('/trust/devices/')) {
      final rawId = path.substring('/trust/devices/'.length);
      lastDeleteId = Uri.decodeComponent(rawId);
      await sendJson(response, <String, Object?>{
        'ok': true,
        'peer_notified': lastDeleteId != 'peer 1',
      });
      return;
    }

    switch (path) {
      case '/trust/health':
        await sendJson(response, <String, Object?>{
          'ok': true,
          'service': 'trust',
        });
      case '/trust/transport':
        await sendJson(response, <String, Object?>{
          'ok': true,
          'http_port': 8768,
          'bluetooth_address': 'AA:BB:CC:DD:EE:FF',
          'bluetooth_channel': 2,
          'bluetooth_bridge': true,
        });
      case '/trust/identity':
        await sendJson(response, identityMap);
      case '/trust/devices':
        await sendJson(
          response,
          badList
              ? <String, Object?>{'devices': 'no-es-lista'}
              : <String, Object?>{
                  'devices': <Object?>[
                    deviceMap,
                    <String, Object?>{'id': 'roto'},
                  ],
                },
        );
      case '/trust/pairing/pending':
        await sendJson(response, <String, Object?>{
          'sessions': <Object?>[sessionMap, 'basura'],
        });
      case '/trust/pairing/status':
        lastStatusQuery = request.uri.queryParameters['pairing_id'];
        await sendJson(
          response,
          lastStatusQuery == 'no-session'
              ? <String, Object?>{}
              : <String, Object?>{'session': sessionMap},
        );
      case '/trust/pairing/start':
        lastStartBody = jsonDecode(body) as Map<String, dynamic>;
        await sendJson(response, <String, Object?>{'session': sessionMap});
      case '/trust/pairing/refresh':
        lastRefreshBody = jsonDecode(body) as Map<String, dynamic>;
        await sendJson(response, <String, Object?>{'session': sessionMap});
      case '/trust/pairing/local-confirm':
        lastConfirmBody = jsonDecode(body) as Map<String, dynamic>;
        await sendJson(response, <String, Object?>{'session': sessionMap});
      case '/trust/pairing/local-reject':
      case '/trust/pairing/local-cancel':
        await sendJson(response, <String, Object?>{'session': sessionMap});
      case '/trust/ping/start':
        lastPingBody = jsonDecode(body) as Map<String, dynamic>;
        await sendJson(response, <String, Object?>{
          'ok': true,
          'ping_id': 'ping-1',
          'latency_ms': 12.5,
          'device': deviceMap,
        });
      case '/trust/events':
        lastEventsQuery = request.uri.queryParameters;
        await sendJson(response, <String, Object?>{
          'events': <Object?>[
            eventMap,
            <String, Object?>{'id': 0},
          ],
          'next': 7,
        });
      default:
        await sendJson(response, null, status: HttpStatus.notFound);
    }
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('trust_client_test_');
    goodRoot = await Directory('${tempDir.path}/good').create();
    otherRoot = await Directory('${tempDir.path}/other').create();
    badRoot = await Directory('${tempDir.path}/bad').create();
    await _writeTokenFile(goodRoot, validToken);
    await _writeTokenFile(otherRoot, otherToken);
    await _writeTokenFile(badRoot, 'short');

    identityMap = <String, dynamic>{
      'device_id': 'local-1',
      'public_key': base64Encode(List<int>.filled(32, 7)),
      'key_id': hexA,
      'fingerprint': hexA,
      'created_at': '2026-01-02T03:04:05.000Z',
      'name': 'Pi de campo',
      'schema_version': 1,
      'algorithm': 'ed25519',
    };

    deviceMap = <String, dynamic>{
      'id': 'peer-1',
      'device_id': 'peer-1',
      'label': 'Portátil',
      'fingerprint': hexB,
      'transport': 'http',
      'paired_at': '2026-01-02T03:04:05.000Z',
      'last_seen_at': '2026-01-02T04:05:06.000Z',
      'address': '127.0.0.1',
      'port': 8765,
      'public_key': base64Encode(List<int>.filled(32, 9)),
      'endpoints': <Object?>[],
    };

    sessionMap = PairingSessionView(
      pairingId: 'pair-1',
      role: PairingRole.initiator,
      phase: PairingPhase.awaitingLocalConfirm,
      transport: PairingTransport.http,
      localDeviceId: 'local-1',
      localName: 'Pi de campo',
      localFingerprint: hexA,
      peerDeviceId: 'peer-1',
      peerName: 'Portátil',
      peerFingerprint: hexB,
      peerPublicKey: List<int>.filled(32, 9),
      sas: '123456',
      localConfirmed: false,
      remoteConfirmed: false,
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      expiresAt: DateTime.utc(2026, 1, 2, 3, 9, 5),
      lastError: null,
      peerEndpoints: const <TrustedEndpoint>[],
    ).toMap();

    eventMap = <String, dynamic>{
      'id': 7,
      'kind': 'paired',
      'device_id': 'peer-1',
      'device_name': 'Portátil',
      'transport': 'http',
      'message': '',
      'at': '2026-01-02T03:04:05.000Z',
    };

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(handle);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');
  });

  setUp(() {
    healthAuth = null;
    corruptJson = false;
    badList = false;
    lastStatusQuery = null;
    lastStartBody = null;
    lastRefreshBody = null;
    lastConfirmBody = null;
    lastPingBody = null;
    lastDeleteId = null;
    lastEventsQuery = const <String, String>{};
    adminTokens = TrustAdminTokenStore(
      rootPath: goodRoot.path,
      crypto: const CryptoEngine(),
    );
    client = TrustedDevicesClient(
      api: TrustHttpApi(),
      adminTokens: adminTokens,
      baseUri: baseUri,
    );
  });

  tearDownAll(() async {
    await server.close(force: true);
    await tempDir.delete(recursive: true);
  });

  test('health no envía token y devuelve ok', () async {
    final result = await client.health();

    expect(result.valueOrNull, isTrue);
    expect(healthAuth, isNull);
  });

  test('transportInfo parsea MAC local y estado del bridge', () async {
    final info = (await client.transportInfo()).valueOrNull;
    expect(info, isNotNull);
    expect(info?.httpPort, 8768);
    expect(info?.bluetoothAddress, 'AA:BB:CC:DD:EE:FF');
    expect(info?.bluetoothChannel, 2);
    expect(info?.bluetoothBridge, isTrue);
    expect(info?.bluetoothAvailable, isTrue);
  });

  test('identity parsea la identidad pública', () async {
    final identity = (await client.identity()).valueOrNull;

    expect(identity, isNotNull);
    expect(identity?.deviceId, 'local-1');
    expect(identity?.name, 'Pi de campo');
    expect(identity?.keyId, hexA);
  });

  test('listDevices descarta el elemento corrupto', () async {
    final devices = (await client.listDevices()).valueOrNull;

    expect(devices, hasLength(1));
    expect(devices?.single.id, 'peer-1');
    expect(devices?.single.label, 'Portátil');
  });

  test('listDevices falla si la lista no es una lista', () async {
    badList = true;

    final error = _errorOf(await client.listDevices());

    expect(error, isA<InvalidOperation>());
    expect(error.code, TrustedDevicesClient.invalidResponseCode);
  });

  test('pending descarta la sesión corrupta', () async {
    final sessions = (await client.pending()).valueOrNull;

    expect(sessions, hasLength(1));
    expect(sessions?.single.pairingId, 'pair-1');
  });

  test('status consulta pairing_id y parsea la sesión', () async {
    final view = (await client.status('pair-1')).valueOrNull;

    expect(lastStatusQuery, 'pair-1');
    expect(view, isNotNull);
    expect(view?.pairingId, 'pair-1');
    expect(view?.sas, '123456');
  });

  test('status falla si la respuesta no trae session', () async {
    final error = _errorOf(await client.status('no-session'));

    expect(error.code, TrustedDevicesClient.invalidResponseCode);
  });

  test('start envía transporte, host y puerto opcional', () async {
    final withPort = await client.start(
      transport: PairingTransport.bt,
      host: 'AA:BB:CC:DD:EE:FF',
      port: 8765,
    );

    expect(lastStartBody, <String, dynamic>{
      'transport': 'bt',
      'host': 'AA:BB:CC:DD:EE:FF',
      'port': 8765,
    });
    expect(withPort.valueOrNull!.pairingId, 'pair-1');

    await client.start(transport: PairingTransport.http, host: '10.0.0.2');

    expect(lastStartBody, <String, dynamic>{
      'transport': 'http',
      'host': '10.0.0.2',
    });
  });

  test('refresh envía el pairing_id', () async {
    final view = (await client.refresh('pair-1')).valueOrNull;

    expect(lastRefreshBody, <String, dynamic>{'pairing_id': 'pair-1'});
    expect(view!.pairingId, 'pair-1');
  });

  test('confirm recorta el sas y lo omite si viene vacío', () async {
    await client.confirm('pair-1', sas: '  654321  ');

    expect(lastConfirmBody, <String, dynamic>{
      'pairing_id': 'pair-1',
      'sas': '654321',
    });

    await client.confirm('pair-1', sas: '   ');

    expect(lastConfirmBody, <String, dynamic>{'pairing_id': 'pair-1'});
  });

  test('reject y cancel devuelven la sesión', () async {
    expect((await client.reject('pair-1')).valueOrNull!.pairingId, 'pair-1');
    expect((await client.cancel('pair-1')).valueOrNull!.pairingId, 'pair-1');
  });

  test('unpair codifica el id en el path y lee peer_notified', () async {
    final notified = (await client.unpair('peer-1')).valueOrNull;

    expect(lastDeleteId, 'peer-1');
    expect(notified!.peerNotified, isTrue);

    final silent = (await client.unpair('peer 1')).valueOrNull;

    expect(lastDeleteId, 'peer 1');
    expect(silent!.peerNotified, isFalse);
  });

  test('ping devuelve latencia y dispositivo', () async {
    final receipt = (await client.ping(
      'peer-1',
      transport: PairingTransport.bt,
    )).valueOrNull;

    expect(lastPingBody, <String, dynamic>{
      'device_id': 'peer-1',
      'transport': 'bt',
    });
    expect(receipt?.pingId, 'ping-1');
    expect(receipt?.latency, const Duration(milliseconds: 13));
    expect(receipt?.device.id, 'peer-1');
  });

  test('events envía since y descarta eventos corruptos', () async {
    final events = (await client.events(since: 3)).valueOrNull;

    expect(lastEventsQuery['since'], '3');
    expect(events, hasLength(1));
    expect(events!.single.id, 7);

    await client.events();

    expect(lastEventsQuery.containsKey('since'), isFalse);
  });

  test('un token distinto produce trust_unauthorized', () async {
    final other = TrustedDevicesClient(
      api: TrustHttpApi(),
      adminTokens: TrustAdminTokenStore(
        rootPath: otherRoot.path,
        crypto: const CryptoEngine(),
      ),
      baseUri: baseUri,
    );

    final error = _errorOf(await other.identity());

    expect(error, isA<CouldNotExecute>());
    expect(error.code, 'trust_unauthorized');
  });

  test('un token inválido en el store falla cerrado', () async {
    final bad = TrustedDevicesClient(
      api: TrustHttpApi(),
      adminTokens: TrustAdminTokenStore(
        rootPath: badRoot.path,
        crypto: const CryptoEngine(),
      ),
      baseUri: baseUri,
    );

    final error = _errorOf(await bad.identity());

    expect(error.code, 'trust_admin_token_invalid');
  });

  test('JSON corrupto produce trust_http_invalid_response', () async {
    corruptJson = true;

    final error = _errorOf(await client.identity());

    expect(error.code, 'trust_http_invalid_response');
  });
}
