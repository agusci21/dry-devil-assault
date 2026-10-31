import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/bettercap/bettercap_api_client.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_api_client_factory.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';

/// Levanta un `HttpServer` efímero en loopback y lo cierra en el teardown.
Future<HttpServer> _bind(
  Future<void> Function(HttpRequest request) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    await handler(request);
  });
  return server;
}

Future<void> _respond(
  HttpRequest request,
  int status,
  String body, {
  ContentType? contentType,
}) async {
  request.response.statusCode = status;
  if (contentType != null) {
    request.response.headers.contentType = contentType;
  }
  request.response.write(body);
  await request.response.close();
}

BettercapApiError _asError(BettercapApiResult result) {
  expect(result, isA<BettercapApiError>());
  return result as BettercapApiError;
}

BettercapApiClient _client(
  int port, {
  Duration getTimeout = const Duration(seconds: 5),
  Duration commandTimeout = const Duration(seconds: 10),
  Duration proxyTimeout = const Duration(seconds: 20),
}) {
  final client = BettercapApiClient(
    port: port,
    username: 'user',
    password: 'pass',
    getTimeout: getTimeout,
    commandTimeout: commandTimeout,
    proxyTimeout: proxyTimeout,
  );
  addTearDown(client.close);
  return client;
}

void main() {
  group('BettercapApiClient GET', () {
    test('envía Basic Auth y decodifica el JSON', () async {
      String? authorization;
      final server = await _bind((request) async {
        authorization = request.headers.value(HttpHeaders.authorizationHeader);
        expect(request.method, 'GET');
        expect(request.uri.path, '/api/session/started-at');
        await _respond(
          request,
          HttpStatus.ok,
          '{"started_at":123}',
          contentType: ContentType.json,
        );
      });
      final client = _client(server.port);

      final result = await client.get('started-at');

      expect(result, isA<BettercapApiOk>());
      expect((result as BettercapApiOk).body, {'started_at': 123});
      expect(authorization, 'Basic ${base64Encode(utf8.encode('user:pass'))}');
    });

    test('acepta un path con barra inicial y un cuerpo vacío', () async {
      final server = await _bind((request) async {
        expect(request.uri.path, '/api/session/started-at');
        await _respond(request, HttpStatus.ok, '');
      });
      final client = _client(server.port);

      final result = await client.get('/started-at');

      expect(result, isA<BettercapApiOk>());
      expect((result as BettercapApiOk).body, isNull);
    });

    test('mapea 401 a unauthorized', () async {
      final server = await _bind(
        (request) => _respond(request, HttpStatus.unauthorized, 'nope'),
      );
      final client = _client(server.port);

      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.unauthorized);
      expect(error.status, HttpStatus.unauthorized);
      expect(error.message, 'nope');
    });

    test('mapea otros 4xx a badRequest', () async {
      final server = await _bind((request) => _respond(request, 418, 'teapot'));
      final client = _client(server.port);

      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.badRequest);
      expect(error.status, 418);
    });

    test('mapea 5xx a server', () async {
      final server = await _bind(
        (request) => _respond(request, HttpStatus.internalServerError, 'boom'),
      );
      final client = _client(server.port);

      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.server);
      expect(error.status, HttpStatus.internalServerError);
    });

    test('rechaza un JSON inválido como malformed', () async {
      final server = await _bind(
        (request) => _respond(request, HttpStatus.ok, 'not-json'),
      );
      final client = _client(server.port);

      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.malformed);
    });

    test('corta respuestas de más de 64 KiB', () async {
      final payload = 'x' * (70 * 1024);
      final server = await _bind((request) async {
        try {
          await _respond(request, HttpStatus.ok, payload);
        } catch (_) {
          // El cliente corta la lectura al superar el tope.
        }
      });
      final client = _client(server.port);

      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.malformed);
      expect(error.message, contains('65536'));
    });
  });

  group('BettercapApiClient POST', () {
    test('envía el comando como JSON con Content-Type', () async {
      String? contentType;
      String? body;
      String? authorization;
      final server = await _bind((request) async {
        expect(request.method, 'POST');
        expect(request.uri.path, '/api/session');
        contentType = request.headers.contentType?.mimeType;
        authorization = request.headers.value(HttpHeaders.authorizationHeader);
        body = await utf8.decoder.bind(request).join();
        await _respond(
          request,
          HttpStatus.ok,
          '{"success":true,"msg":"ok"}',
          contentType: ContentType.json,
        );
      });
      final client = _client(server.port);

      final result = await client.postCommand('net.show');

      expect(result, isA<BettercapApiOk>());
      expect((result as BettercapApiOk).body, {'success': true, 'msg': 'ok'});
      expect(contentType, 'application/json');
      expect(jsonDecode(body!), {'cmd': 'net.show'});
      expect(authorization, 'Basic ${base64Encode(utf8.encode('user:pass'))}');
    });

    test('mapea 400 a badRequest conservando el texto del módulo', () async {
      final server = await _bind(
        (request) =>
            _respond(request, HttpStatus.badRequest, 'module not found'),
      );
      final client = _client(server.port);

      final error = _asError(await client.postCommand('bad.cmd'));

      expect(error.kind, BettercapApiErrorKind.badRequest);
      expect(error.status, HttpStatus.badRequest);
      expect(error.message, 'module not found');
    });

    test('aplica el timeout de proxy a http.proxy on', () async {
      final server = await _bind((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        try {
          await _respond(request, HttpStatus.ok, '{"success":true}');
        } catch (_) {
          // El cliente ya cerró por timeout.
        }
      });
      final client = _client(
        server.port,
        commandTimeout: const Duration(seconds: 5),
        proxyTimeout: const Duration(milliseconds: 50),
      );

      final error = _asError(await client.postCommand('http.proxy on'));

      expect(error.kind, BettercapApiErrorKind.timeout);
    });
  });

  group('BettercapApiClient fallos de red', () {
    test('timeout de GET se mapea a timeout', () async {
      final server = await _bind((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        try {
          await _respond(request, HttpStatus.ok, '{"ok":true}');
        } catch (_) {
          // El cliente ya cerró por timeout.
        }
      });
      final client = _client(
        server.port,
        getTimeout: const Duration(milliseconds: 50),
      );

      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.timeout);
    });

    test('conexión rechazada se mapea a connection', () async {
      final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close(force: true);
      final client = _client(port);

      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.connection);
    });

    test('close es idempotente y corta peticiones posteriores', () async {
      final client = BettercapApiClient(
        port: 1,
        username: 'user',
        password: 'pass',
      );

      await client.close();
      await client.close();
      final error = _asError(await client.get('started-at'));

      expect(error.kind, BettercapApiErrorKind.connection);
    });
  });

  group('BettercapApiError', () {
    test('toString incluye categoría, status y mensaje', () {
      const error = BettercapApiError(
        BettercapApiErrorKind.timeout,
        status: 504,
        message: 'slow',
      );

      expect(error.toString(), contains('timeout'));
      expect(error.toString(), contains('504'));
      expect(error.toString(), contains('slow'));
    });
  });

  group('BettercapApiClientFactory', () {
    test('crea un cliente con la configuración recibida', () async {
      final server = await _bind((request) async {
        expect(request.uri.path, '/api/session/started-at');
        await _respond(request, HttpStatus.ok, '{"ok":true}');
      });
      final factory = BettercapApiClientFactory(
        getTimeout: const Duration(seconds: 1),
      );

      final client = factory.create(
        port: server.port,
        username: 'user',
        password: 'pass',
      );
      addTearDown(client.close);

      expect(client, isA<IBettercapApiClient>());
      expect(await client.get('started-at'), isA<BettercapApiOk>());
    });
  });
}
