import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/control_server/control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_input.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';

typedef _ExecuteHandler = Future<Result<Map<String, dynamic>>> Function(
  ControlOperationContext context,
);

final class _FakeOperation implements IControlOperation {
  _FakeOperation({
    required this.module,
    required this.action,
    required this.descriptor,
    this.handler,
    this.onCancel,
  });

  @override
  final String module;

  @override
  final String action;

  @override
  final ControlActionDescriptor descriptor;

  _ExecuteHandler? handler;
  void Function()? onCancel;
  int cancelCalls = 0;
  ControlOperationContext? lastContext;

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    lastContext = context;
    final callback = handler;
    if (callback == null) return const Success({});
    return callback(context);
  }

  @override
  void cancel() {
    cancelCalls++;
    onCancel?.call();
  }
}

final class _RecordingBus implements IOperationUiBus {
  final List<OperationUiEvent> published = [];

  @override
  Stream<OperationUiEvent> get events => const Stream.empty();

  @override
  void publish(OperationUiEvent event) => published.add(event);
}

final class _TestClient {
  _TestClient._(this._socket, this._lines);

  static Future<_TestClient> connect(int port) async {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      port,
      timeout: const Duration(seconds: 2),
    );
    final lines = StreamIterator<String>(
      socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter()),
    );
    return _TestClient._(socket, lines);
  }

  final Socket _socket;
  final StreamIterator<String> _lines;

  Future<void> send(Map<String, dynamic> message) async {
    await sendRaw(jsonEncode(message));
  }

  Future<void> sendRaw(String line) async {
    _socket.add(utf8.encode('$line\n'));
    await _socket.flush();
  }

  Future<void> writePartial(String data) async {
    _socket.add(utf8.encode(data));
    await _socket.flush();
  }

  Future<Map<String, dynamic>> next() async {
    final hasNext = await _lines.moveNext().timeout(const Duration(seconds: 2));
    expect(hasNext, isTrue);
    return Map<String, dynamic>.from(jsonDecode(_lines.current) as Map);
  }

  Future<bool> get ended async {
    try {
      final hasNext = await _lines.moveNext().timeout(
        const Duration(seconds: 2),
      );
      return !hasNext;
    } catch (_) {
      return true;
    }
  }

  void destroy() => _socket.destroy();

  void close() => _socket.destroy();
}

const _scanDescriptor = ControlActionDescriptor(
  id: 'scan',
  label: 'Escaneo de red',
  arguments: [
    ControlArgumentSchema(
      name: 'target',
      label: 'Objetivo',
      type: ControlArgumentType.string,
      required: true,
      defaultValue: '192.168.1.0/24',
    ),
  ],
);

const _pingDescriptor = ControlActionDescriptor(
  id: 'ping',
  label: 'Prueba de enlace',
);

_FakeOperation _scanOp({_ExecuteHandler? handler, void Function()? onCancel}) {
  return _FakeOperation(
    module: 'nmap',
    action: 'scan',
    descriptor: _scanDescriptor,
    handler: handler,
    onCancel: onCancel,
  );
}

_FakeOperation _pingOp() {
  return _FakeOperation(
    module: 'system',
    action: 'ping',
    descriptor: _pingDescriptor,
  );
}

Future<ControlServer> _startServer(
  List<IControlOperation> operations, {
  IOperationUiBus? uiBus,
}) async {
  final server = ControlServer(
    codec: const NdjsonCodec(),
    registry: OperationRegistry(operations),
    uiBus: uiBus ?? _RecordingBus(),
    input: StartControlServerInput(port: 0),
  );
  final output = await server.start();
  expect(output, isA<StartControlServerSuccess>());
  return server;
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met before timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('ControlServer', () {
    test('input defaults to loopback and port 8765', () {
      final input = StartControlServerInput();

      expect(input.address, InternetAddress.loopbackIPv4);
      expect(input.port, 8765);
    });

    test('hello reports the protocol, device and module ids', () async {
      final server = await _startServer([_scanOp(), _pingOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({'v': 1, 'id': '1', 'type': 'hello'});
      final reply = await client.next();

      expect(reply['id'], '1');
      expect(reply['type'], 'hello');
      expect(reply['protocol'], 'dry-devil-control');
      expect(reply['version'], 1);
      expect(reply['device'], Platform.localHostname);
      expect(reply['modules'], ['nmap', 'system']);
    });

    test('catalog serializes the registered modules', () async {
      final server = await _startServer([_scanOp(), _pingOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({'v': 1, 'id': '2', 'type': 'catalog'});
      final reply = await client.next();

      expect(reply['type'], 'catalog');
      final modules = reply['modules'] as List;
      expect(modules.map((module) => (module as Map)['id']), [
        'nmap',
        'system',
      ]);
      final scan = (modules.first as Map)['actions'] as List;
      final action = scan.first as Map;
      expect(action['id'], 'scan');
      final argument = (action['arguments'] as List).first as Map;
      expect(argument['name'], 'target');
      expect(argument['type'], 'string');
    });

    test('ping answers pong', () async {
      final server = await _startServer([_scanOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({'v': 1, 'id': '5', 'type': 'ping'});
      final reply = await client.next();

      expect(reply, {'v': 1, 'id': '5', 'type': 'pong'});
    });

    test('execute streams output, progress and result', () async {
      final operation = _scanOp(
        handler: (context) async {
          context.emitOutput('stdout', 'hola\n');
          context.emitProgress(40, 'mitad');
          context.emitProgress(60, null);
          return const Success<Map<String, dynamic>>({
            'exitCode': 7,
            'hosts': 2,
          });
        },
      );
      final server = await _startServer([operation]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
        'arguments': {'target': '10.0.0.0/24'},
      });

      expect((await client.next())['type'], 'accepted');

      final output = await client.next();
      expect(output['type'], 'output');
      expect(output['stream'], 'stdout');
      expect(output['data'], 'hola\n');

      final firstProgress = await client.next();
      expect(firstProgress['type'], 'progress');
      expect(firstProgress['percent'], 40);
      expect(firstProgress['message'], 'mitad');

      final secondProgress = await client.next();
      expect(secondProgress['type'], 'progress');
      expect(secondProgress['percent'], 60);
      expect(secondProgress.containsKey('message'), isFalse);

      final result = await client.next();
      expect(result['type'], 'result');
      expect(result['status'], 'ok');
      expect(result['exitCode'], 7);
      expect(result['data'], {'hosts': 2});

      final context = operation.lastContext!;
      expect(context.impactUi, isFalse);
      expect(context.arguments.string('target').valueOrNull, '10.0.0.0/24');
    });

    test('execute defaults exitCode to zero when absent', () async {
      final server = await _startServer([
        _scanOp(
          handler: (context) async =>
              const Success<Map<String, dynamic>>({'value': 1}),
        ),
      ]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
      });

      expect((await client.next())['type'], 'accepted');
      final result = await client.next();

      expect(result['exitCode'], 0);
      expect(result['data'], {'value': 1});
    });

    test('execute with impactUi publishes UI events', () async {
      final bus = _RecordingBus();
      final server = await _startServer([
        _scanOp(
          handler: (context) async {
            context.emitOutput('stdout', 'x');
            context.emitProgress(10, 'progreso');
            return const Success<Map<String, dynamic>>({'exitCode': 0});
          },
        ),
      ], uiBus: bus);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
        'impactUi': true,
      });

      expect((await client.next())['type'], 'accepted');
      await client.next();
      await client.next();
      expect((await client.next())['type'], 'result');

      expect(bus.published.map((event) => event.phase), [
        OperationUiPhase.started,
        OperationUiPhase.output,
        OperationUiPhase.output,
        OperationUiPhase.finished,
      ]);
      expect(bus.published.first.module, 'nmap');
      expect(bus.published.first.action, 'scan');
      expect(bus.published[1].data, 'x');
      expect(bus.published[2].data, 'progreso');
      expect(bus.published.last.data, 'ok');
    });

    test('execute rejects an unknown operation', () async {
      final server = await _startServer([_scanOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'missing',
      });
      final reply = await client.next();

      expect(reply['type'], 'error');
      expect(reply['code'], 'not_found');
    });

    test('execute requires module and action', () async {
      final server = await _startServer([_scanOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({'v': 1, 'id': '3', 'type': 'execute'});
      final reply = await client.next();

      expect(reply['type'], 'error');
      expect(reply['code'], 'invalid_operation');
    });

    test('execute validates the arguments container', () async {
      final server = await _startServer([_scanOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
        'arguments': 'invalid',
      });
      final reply = await client.next();

      expect(reply['type'], 'error');
      expect(reply['code'], 'invalid_argument:arguments');
    });

    test('execute reports busy while another operation runs', () async {
      final completer = Completer<Result<Map<String, dynamic>>>();
      final operation = _scanOp(handler: (context) => completer.future);
      final server = await _startServer([operation]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '1',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
      });
      expect((await client.next())['type'], 'accepted');

      await client.send({
        'v': 1,
        'id': '2',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
      });
      final busy = await client.next();
      expect(busy['type'], 'error');
      expect(busy['code'], 'busy');

      await client.send({'v': 1, 'id': '4', 'type': 'cancel', 'target': '999'});
      final notFound = await client.next();
      expect(notFound['type'], 'error');
      expect(notFound['code'], 'not_found');

      completer.complete(const Success<Map<String, dynamic>>({'exitCode': 0}));
      expect((await client.next())['type'], 'result');
    });

    test('cancel targets the operation in progress', () async {
      final completer = Completer<Result<Map<String, dynamic>>>();
      final operation = _scanOp(
        handler: (context) => completer.future,
        onCancel: () {
          if (!completer.isCompleted) {
            completer.complete(
              const Success<Map<String, dynamic>>({'exitCode': 0}),
            );
          }
        },
      );
      final server = await _startServer([operation]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
      });
      expect((await client.next())['type'], 'accepted');

      await client.send({'v': 1, 'id': '4', 'type': 'cancel', 'target': '3'});
      final cancelled = await client.next();
      expect(cancelled['type'], 'cancelled');
      expect(cancelled['target'], '3');
      expect(operation.cancelCalls, 1);
      expect((await client.next())['type'], 'result');
    });

    test('cancel without an active operation reports not_found', () async {
      final server = await _startServer([_scanOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({'v': 1, 'id': '4', 'type': 'cancel', 'target': '3'});
      final reply = await client.next();

      expect(reply['type'], 'error');
      expect(reply['code'], 'not_found');
    });

    test(
      'invalid lines report invalid_message and keep the server alive',
      () async {
        final server = await _startServer([_scanOp()]);
        addTearDown(server.stop);
        final client = await _TestClient.connect(server.port!);
        addTearDown(client.close);

        await client.sendRaw('not-json');
        final broken = await client.next();
        expect(broken['type'], 'error');
        expect(broken['code'], 'invalid_message');
        expect(broken['id'], '');

        await client.send({'id': 'abc'});
        final missingType = await client.next();
        expect(missingType['type'], 'error');
        expect(missingType['code'], 'invalid_message');
        expect(missingType['id'], 'abc');

        await client.send({'v': 1, 'id': '5', 'type': 'ping'});
        expect((await client.next())['type'], 'pong');
      },
    );

    test('unknown message types report invalid_message', () async {
      final server = await _startServer([_scanOp()]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({'v': 1, 'id': 'x', 'type': 'unknown'});
      final reply = await client.next();

      expect(reply['type'], 'error');
      expect(reply['code'], 'invalid_message');
      expect(reply['id'], 'x');
    });

    test('execute forwards the AppError code on failure', () async {
      final server = await _startServer([
        _scanOp(
          handler: (context) async =>
              const Failure<Map<String, dynamic>>(CouldNotExecute('boom')),
        ),
      ]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
      });
      expect((await client.next())['type'], 'accepted');
      final reply = await client.next();

      expect(reply['type'], 'error');
      expect(reply['code'], 'boom');
      expect(reply['message'], 'boom');
    });

    test('execute normalizes an unexpected exception', () async {
      final server = await _startServer([
        _scanOp(handler: (context) async => throw StateError('boom')),
      ]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);
      addTearDown(client.close);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
      });
      expect((await client.next())['type'], 'accepted');
      final reply = await client.next();

      expect(reply['type'], 'error');
      expect(reply['code'], 'unexpected_error');
      expect(reply['message'], contains('boom'));
    });

    test('client disconnect cancels the operation and accepts again', () async {
      final completer = Completer<Result<Map<String, dynamic>>>();
      final operation = _scanOp(
        handler: (context) => completer.future,
        onCancel: () {
          if (!completer.isCompleted) {
            completer.complete(
              const Success<Map<String, dynamic>>({'exitCode': 0}),
            );
          }
        },
      );
      final server = await _startServer([operation]);
      addTearDown(server.stop);
      final client = await _TestClient.connect(server.port!);

      await client.send({
        'v': 1,
        'id': '3',
        'type': 'execute',
        'module': 'nmap',
        'action': 'scan',
      });
      expect((await client.next())['type'], 'accepted');
      await client.writePartial('partial');
      client.destroy();

      await _waitFor(() => operation.cancelCalls == 1);

      final second = await _TestClient.connect(server.port!);
      addTearDown(second.close);
      await second.send({'v': 1, 'id': '9', 'type': 'ping'});
      expect((await second.next())['type'], 'pong');
    });

    test('start reports a bind failure', () async {
      final blocker = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(blocker.close);
      final server = ControlServer(
        codec: const NdjsonCodec(),
        registry: OperationRegistry([]),
        uiBus: _RecordingBus(),
        input: StartControlServerInput(port: blocker.port),
      );

      final output = await server.start();

      expect(output, isA<StartControlServerFailed>());
      final failed = output as StartControlServerFailed;
      expect(failed.error, isA<CouldNotExecute>());
      expect(failed.error.code, 'control_bind_failed');
      expect(server.isRunning, isFalse);
      expect(server.port, isNull);
    });

    test('start is idempotent while the server is running', () async {
      final server = await _startServer([]);
      addTearDown(server.stop);

      final output = await server.start();

      expect(output, isA<StartControlServerSuccess>());
      expect((output as StartControlServerSuccess).port, server.port);
    });

    test('stop closes the server and every client', () async {
      final server = await _startServer([]);
      final client = await _TestClient.connect(server.port!);
      await client.send({'v': 1, 'id': '1', 'type': 'ping'});
      expect((await client.next())['type'], 'pong');

      await server.stop();

      expect(server.isRunning, isFalse);
      expect(server.port, isNull);
      expect(await client.ended, isTrue);

      await server.stop();
    });
  });
}
