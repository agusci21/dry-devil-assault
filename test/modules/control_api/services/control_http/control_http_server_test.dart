import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/tls/i_tls_certificate_provider.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/control_http/control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_input.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_output.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';

typedef _ExecuteHandler = Future<Result<Map<String, dynamic>>> Function(
  ControlOperationContext context,
);

const _pingDescriptor = ControlActionDescriptor(
  id: 'ping',
  label: 'Prueba de enlace',
  arguments: [
    ControlArgumentSchema(
      name: 'target',
      label: 'Objetivo',
      type: ControlArgumentType.string,
    ),
  ],
);

final class _TestOperation implements IControlOperation {
  _TestOperation({this.handler, this.onCancel});

  final _ExecuteHandler? handler;
  final void Function()? onCancel;
  int cancelCalls = 0;

  @override
  String get module => 'system';

  @override
  String get action => 'ping';

  @override
  ControlActionDescriptor get descriptor => _pingDescriptor;

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) {
    final callback = handler;
    if (callback != null) return callback(context);
    return Future.value(const Success<Map<String, dynamic>>({'exitCode': 0}));
  }

  @override
  void cancel() {
    cancelCalls++;
    onCancel?.call();
  }
}

final class _NoopUiBus implements IOperationUiBus {
  const _NoopUiBus();

  @override
  Stream<OperationUiEvent> get events => const Stream<OperationUiEvent>.empty();

  @override
  void publish(OperationUiEvent event) {}
}

final class _FakeTlsProvider implements ITlsCertificateProvider {
  _FakeTlsProvider(this.result);

  final Result<SecurityContext> result;
  int calls = 0;
  String? directory;

  @override
  Future<Result<SecurityContext>> load({required String directory}) async {
    calls++;
    this.directory = directory;
    return result;
  }
}

Future<ControlHttpServer> _startServer({
  bool requireAuth = false,
  String token = '',
  bool useTls = false,
  ITlsCertificateProvider? tlsProvider,
  IControlOperation? operation,
}) async {
  final server = ControlHttpServer(
    codec: const NdjsonCodec(),
    registry: OperationRegistry([operation ?? _TestOperation()]),
    uiBus: const _NoopUiBus(),
    tlsProvider:
        tlsProvider ??
        _FakeTlsProvider(
          const Failure<SecurityContext>(
            CouldNotExecute('tls_certificate_failed'),
          ),
        ),
  );
  addTearDown(server.stop);
  final output = await server.start(
    StartControlHttpInput(
      port: 0,
      bindAddress: '127.0.0.1',
      requireAuth: requireAuth,
      token: token,
      useTls: useTls,
      tlsDirectory: '/tmp/dry-devil-test-tls',
    ),
  );
  expect(output, isA<StartControlHttpSuccess>());
  return server;
}

Uri _uri(ControlHttpServer server, String path) {
  return Uri.parse('${server.scheme}://127.0.0.1:${server.port}$path');
}

String _wsUri(ControlHttpServer server, String query) {
  return '${server.scheme == 'https' ? 'wss' : 'ws'}://127.0.0.1:'
      '${server.port}/v1/control/ws$query';
}

Future<HttpClientResponse> _send(
  HttpClient client,
  ControlHttpServer server,
  String method,
  String path, {
  Map<String, String> headers = const {},
  String? body,
  List<int>? bytes,
}) async {
  final request = await client.openUrl(method, _uri(server, path));
  headers.forEach(request.headers.set);
  if (body != null) request.write(body);
  if (bytes != null) request.add(bytes);
  return request.close();
}

Future<String> _body(HttpClientResponse response) {
  return response.transform(utf8.decoder).join();
}

String _pingLine(String id) {
  return '${jsonEncode({'v': 1, 'id': id, 'type': 'ping'})}\n';
}

Future<Map<String, dynamic>> _nextMessage(
  StreamIterator<dynamic> iterator,
) async {
  final hasNext = await iterator.moveNext().timeout(const Duration(seconds: 3));
  expect(hasNext, isTrue, reason: 'expected another websocket frame');
  final value = iterator.current;
  expect(value, isA<String>());
  return Map<String, dynamic>.from(jsonDecode(value as String) as Map);
}

Future<void> _writeMessage(
  WebSocket socket,
  Map<String, dynamic> message,
) async {
  socket.add(jsonEncode(message));
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met before timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Sends a raw WebSocket upgrade request and reads until the busy body arrives.
///
/// A plain `HttpClient` normalizes the `Connection` header, and keeping the
/// socket open after a 409 would never reach EOF, so the helper completes as
/// soon as the NDJSON error is visible and then tears the socket down.
Future<String> _rawUpgrade(ControlHttpServer server, String path) async {
  final socket = await Socket.connect('127.0.0.1', server.port!);
  final buffer = StringBuffer();
  final response = Completer<String>();
  late final StreamSubscription<String> subscription;
  subscription = socket
      .cast<List<int>>()
      .transform(utf8.decoder)
      .listen(
        (chunk) {
          buffer.write(chunk);
          if (!response.isCompleted &&
              buffer.toString().contains('"code":"busy"')) {
            response.complete(buffer.toString());
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!response.isCompleted) response.completeError(error, stackTrace);
        },
        onDone: () {
          if (!response.isCompleted) response.complete(buffer.toString());
        },
      );

  socket.write(
    'GET $path HTTP/1.1\r\n'
    'Host: 127.0.0.1\r\n'
    'Connection: Upgrade\r\n'
    'Upgrade: websocket\r\n'
    'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n'
    'Sec-WebSocket-Version: 13\r\n\r\n',
  );
  await socket.flush();

  try {
    return await response.future.timeout(const Duration(seconds: 3));
  } finally {
    await subscription.cancel();
    socket.destroy();
  }
}

void main() {
  group('ControlHttpServer', () {
    test('serves health without authentication', () async {
      final server = await _startServer(requireAuth: true, token: 'secret');
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(client, server, 'GET', '/v1/health');
      final body = jsonDecode(await _body(response)) as Map<String, dynamic>;

      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers.contentType?.mimeType, 'application/json');
      expect(body, {
        'status': 'ok',
        'service': 'dry-devil-control',
        'version': 1,
        'tls': false,
      });
      expect(server.isRunning, isTrue);
      expect(server.port, greaterThan(0));
      expect(server.scheme, 'http');
    });

    test('rejects control requests without a bearer token', () async {
      final server = await _startServer(requireAuth: true, token: 'secret');
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(
        client,
        server,
        'POST',
        '/v1/control',
        body: _pingLine('1'),
      );
      expect(response.statusCode, HttpStatus.unauthorized);
      expect(response.headers.contentType?.mimeType, 'application/json');
      expect(jsonDecode(await _body(response)), {
        'v': 1,
        'type': 'error',
        'code': 'unauthorized',
        'message': 'unauthorized',
      });
    });

    test('accepts the token from the Authorization header', () async {
      final server = await _startServer(requireAuth: true, token: 'secret');
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(
        client,
        server,
        'POST',
        '/v1/control',
        headers: {'Authorization': 'Bearer secret'},
        body: _pingLine('1'),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers.contentType?.mimeType, 'application/x-ndjson');
      final message = Map<String, dynamic>.from(
        jsonDecode((await _body(response)).trim()) as Map,
      );
      expect(message['id'], '1');
      expect(message['type'], 'pong');
    });

    test('accepts the token from the query string', () async {
      final server = await _startServer(requireAuth: true, token: 'secret');
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(
        client,
        server,
        'POST',
        '/v1/control?token=secret',
        body: _pingLine('2'),
      );

      expect(response.statusCode, HttpStatus.ok);
      final message = Map<String, dynamic>.from(
        jsonDecode((await _body(response)).trim()) as Map,
      );
      expect(message['id'], '2');
      expect(message['type'], 'pong');
    });

    test('allows anonymous control when authentication is disabled', () async {
      final server = await _startServer(requireAuth: false, token: 'secret');
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(
        client,
        server,
        'POST',
        '/v1/control',
        body: _pingLine('3'),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect((await _body(response)).trim(), contains('"type":"pong"'));
    });

    test('returns 404 for unknown routes, methods and plain ws GET', () async {
      final server = await _startServer();
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final unknown = await _send(client, server, 'GET', '/v1/nope');
      expect(unknown.statusCode, HttpStatus.notFound);
      expect(jsonDecode(await _body(unknown)), {
        'v': 1,
        'type': 'error',
        'code': 'not_found',
        'message': 'not_found',
      });

      final wrongMethod = await _send(client, server, 'PUT', '/v1/control');
      expect(wrongMethod.statusCode, HttpStatus.notFound);
      expect(
        (jsonDecode(await _body(wrongMethod)) as Map)['code'],
        'not_found',
      );

      final plainWebSocket = await _send(
        client,
        server,
        'GET',
        '/v1/control/ws',
      );
      expect(plainWebSocket.statusCode, HttpStatus.notFound);
      expect(
        (jsonDecode(await _body(plainWebSocket)) as Map)['code'],
        'not_found',
      );
    });

    test('answers one line per request line', () async {
      final server = await _startServer();
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(
        client,
        server,
        'POST',
        '/v1/control',
        body:
            '${jsonEncode({'v': 1, 'id': '1', 'type': 'hello'})}\n'
            '${_pingLine('2')}',
      );
      final lines = const LineSplitter()
          .convert(await _body(response))
          .map((line) => Map<String, dynamic>.from(jsonDecode(line) as Map))
          .toList();

      expect(response.statusCode, HttpStatus.ok);
      expect(lines.map((message) => message['type']), ['hello', 'pong']);
      expect(lines.map((message) => message['id']), ['1', '2']);
    });

    test('streams operation output before the result', () async {
      final gate = Completer<Result<Map<String, dynamic>>>();
      final operation = _TestOperation(
        handler: (context) {
          context.emitOutput('stdout', 'live');
          return gate.future;
        },
      );
      final server = await _startServer(operation: operation);
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(
        client,
        server,
        'POST',
        '/v1/control',
        body:
            '${jsonEncode({'v': 1, 'id': '7', 'type': 'execute', 'module': 'system', 'action': 'ping'})}\n',
      );
      final lines = <String>[];
      final done = Completer<void>();
      final subscription = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            lines.add,
            onDone: done.complete,
            onError: (Object error, StackTrace stackTrace) {
              if (!done.isCompleted) done.completeError(error, stackTrace);
            },
          );
      addTearDown(subscription.cancel);

      await _waitFor(
        () =>
            lines.any((line) => (jsonDecode(line) as Map)['type'] == 'output'),
      );
      expect(
        lines.map((line) => (jsonDecode(line) as Map)['type']),
        containsAllInOrder(['accepted', 'output']),
      );

      gate.complete(
        const Success<Map<String, dynamic>>({'exitCode': 0, 'done': true}),
      );
      await done.future.timeout(const Duration(seconds: 3));

      final types = lines
          .map((line) => (jsonDecode(line) as Map)['type'])
          .toList();
      expect(types, ['accepted', 'output', 'result']);
      final result = Map<String, dynamic>.from(jsonDecode(lines.last) as Map);
      expect(result['status'], 'ok');
      expect(result['data'], {'done': true});
    });

    test('closes cleanly on an empty request body', () async {
      final server = await _startServer();
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(client, server, 'POST', '/v1/control');

      expect(response.statusCode, HttpStatus.ok);
      expect(await _body(response), isEmpty);
    });

    test('drops malformed UTF-8 and closes the response', () async {
      final server = await _startServer();
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final response = await _send(
        client,
        server,
        'POST',
        '/v1/control',
        bytes: const [0xff, 0xfe, 0xfd],
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(await _body(response), isEmpty);
    });

    test('websocket answers hello, catalog and execute', () async {
      final operation = _TestOperation(
        handler: (context) {
          context.emitOutput('stdout', 'live');
          return Future.value(
            const Success<Map<String, dynamic>>({'exitCode': 0}),
          );
        },
      );
      final server = await _startServer(
        requireAuth: true,
        token: 'secret',
        operation: operation,
      );
      final socket = await WebSocket.connect(_wsUri(server, '?token=secret'));
      final iterator = StreamIterator<dynamic>(socket);
      addTearDown(() async {
        await socket.close();
        await iterator.cancel();
      });

      await _writeMessage(socket, {'v': 1, 'id': '1', 'type': 'hello'});
      final hello = await _nextMessage(iterator);
      expect(hello['type'], 'hello');
      expect(hello['protocol'], 'dry-devil-control');
      expect(hello['version'], 1);
      expect(hello['modules'], ['system']);

      await _writeMessage(socket, {'v': 1, 'id': '2', 'type': 'catalog'});
      final catalog = await _nextMessage(iterator);
      expect(catalog['type'], 'catalog');
      final modules = catalog['modules'] as List;
      expect((modules.single as Map)['id'], 'system');

      await _writeMessage(socket, {
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'system',
        'action': 'ping',
      });
      final accepted = await _nextMessage(iterator);
      final output = await _nextMessage(iterator);
      final result = await _nextMessage(iterator);
      expect(accepted['type'], 'accepted');
      expect(output['type'], 'output');
      expect(output['data'], 'live');
      expect(result['type'], 'result');
      expect(result['status'], 'ok');
    });

    test('rejects a second control client while one is active', () async {
      final server = await _startServer(requireAuth: true, token: 'secret');
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final socket = await WebSocket.connect(_wsUri(server, '?token=secret'));
      final iterator = StreamIterator<dynamic>(socket);

      final busy = await _send(
        client,
        server,
        'POST',
        '/v1/control',
        headers: {'Authorization': 'Bearer secret'},
        body: _pingLine('1'),
      );
      expect(busy.statusCode, HttpStatus.conflict);
      expect(busy.headers.contentType?.mimeType, 'application/x-ndjson');
      final busyBody = await _body(busy);
      expect(busyBody.endsWith('\n'), isTrue);
      expect(jsonDecode(busyBody.trim()), {
        'v': 1,
        'type': 'error',
        'code': 'busy',
        'message': 'busy',
      });

      final raw = await _rawUpgrade(server, '/v1/control/ws?token=secret');
      expect(raw, startsWith('HTTP/1.1 409'));
      expect(raw, contains('"code":"busy"'));
      expect(raw, contains('"message":"busy"'));
      await expectLater(
        WebSocket.connect(_wsUri(server, '?token=secret')),
        throwsA(isA<WebSocketException>()),
      );

      await socket.close();
      await iterator.cancel();

      String? lastType;
      for (var attempt = 0; attempt < 100; attempt++) {
        final response = await _send(
          client,
          server,
          'POST',
          '/v1/control',
          headers: {'Authorization': 'Bearer secret'},
          body: _pingLine('2'),
        );
        final text = await _body(response);
        if (response.statusCode == HttpStatus.ok) {
          lastType = (jsonDecode(text.trim()) as Map)['type'] as String?;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(lastType, 'pong');
    });

    test('stop closes the listener and is idempotent', () async {
      final server = await _startServer();
      expect(server.isRunning, isTrue);

      await server.stop();
      expect(server.isRunning, isFalse);
      expect(server.port, isNull);
      expect(server.scheme, isNull);

      await server.stop();
      expect(server.isRunning, isFalse);
    });

    test('stop closes the active websocket session', () async {
      final gate = Completer<Result<Map<String, dynamic>>>();
      final operation = _TestOperation(
        handler: (context) => gate.future,
        onCancel: () {
          if (!gate.isCompleted) {
            gate.complete(const Success<Map<String, dynamic>>({'exitCode': 0}));
          }
        },
      );
      final server = await _startServer(operation: operation);
      final socket = await WebSocket.connect(_wsUri(server, ''));
      final iterator = StreamIterator<dynamic>(socket);
      addTearDown(() async {
        await socket.close();
        await iterator.cancel();
      });

      await _writeMessage(socket, {
        'v': 1,
        'id': '1',
        'type': 'execute',
        'module': 'system',
        'action': 'ping',
      });
      await _nextMessage(iterator);

      await server.stop();

      expect(server.isRunning, isFalse);
      expect(operation.cancelCalls, 1);
    });

    test('start is idempotent while running', () async {
      final server = await _startServer();
      final firstPort = server.port;
      final firstScheme = server.scheme;

      final output = await server.start(
        StartControlHttpInput(port: 0, bindAddress: '127.0.0.1'),
      );

      expect(output, isA<StartControlHttpSuccess>());
      final success = output as StartControlHttpSuccess;
      expect(success.port, firstPort);
      expect(success.scheme, firstScheme);
      expect(server.port, firstPort);
    });

    test('reports a bind failure', () async {
      final first = await _startServer();
      final second = ControlHttpServer(
        codec: const NdjsonCodec(),
        registry: OperationRegistry([_TestOperation()]),
        uiBus: const _NoopUiBus(),
        tlsProvider: _FakeTlsProvider(
          const Failure<SecurityContext>(
            CouldNotExecute('tls_certificate_failed'),
          ),
        ),
      );
      addTearDown(second.stop);

      final output = await second.start(
        StartControlHttpInput(
          port: first.port!,
          bindAddress: '127.0.0.1',
          requireAuth: false,
        ),
      );

      expect(output, isA<StartControlHttpFailed>());
      final error = (output as StartControlHttpFailed).error;
      expect(error.code, 'control_http_start_failed');
      expect(second.isRunning, isFalse);
      expect(second.port, isNull);
      expect(second.scheme, isNull);
    });

    test('starts with TLS and delegates certificate loading', () async {
      final provider = _FakeTlsProvider(Success(SecurityContext()));
      final server = await _startServer(useTls: true, tlsProvider: provider);

      expect(server.isRunning, isTrue);
      expect(server.scheme, 'https');
      expect(provider.calls, 1);
      expect(provider.directory, '/tmp/dry-devil-test-tls');
    });

    test('reports a TLS provider failure', () async {
      final provider = _FakeTlsProvider(
        const Failure<SecurityContext>(
          CouldNotExecute('tls_certificate_failed'),
        ),
      );
      final server = ControlHttpServer(
        codec: const NdjsonCodec(),
        registry: OperationRegistry([_TestOperation()]),
        uiBus: const _NoopUiBus(),
        tlsProvider: provider,
      );
      addTearDown(server.stop);

      final output = await server.start(
        StartControlHttpInput(port: 0, bindAddress: '127.0.0.1', useTls: true),
      );

      expect(output, isA<StartControlHttpFailed>());
      expect(
        (output as StartControlHttpFailed).error.code,
        'tls_certificate_failed',
      );
      expect(server.isRunning, isFalse);
    });
  });
}
