import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/control_session/control_session.dart';
import 'package:dry_devil/modules/control_api/services/control_session/i_control_line_channel.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';

typedef _ExecuteHandler = Future<Result<Map<String, dynamic>>> Function(
  ControlOperationContext context,
);

final class _FakeChannel implements IControlLineChannel {
  final List<String> written = [];
  bool closed = false;
  bool failClose = false;

  @override
  Future<void> sendLine(String line) async {
    written.add(line);
  }

  @override
  Future<void> close() async {
    closed = true;
    if (failClose) throw StateError('close_failed');
  }

  List<Map<String, dynamic>> get messages => [
    for (final line in written)
      Map<String, dynamic>.from(jsonDecode(line) as Map),
  ];
}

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

ControlSession _session(
  _FakeChannel channel, {
  List<IControlOperation> operations = const [],
  IOperationUiBus? uiBus,
}) {
  return ControlSession(
    codec: const NdjsonCodec(),
    registry: OperationRegistry(operations),
    uiBus: uiBus ?? _RecordingBus(),
    channel: channel,
  );
}

Future<void> _settle() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met before timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

String _line(Map<String, dynamic> message) => jsonEncode(message);

void main() {
  group('ControlSession', () {
    test('hello reports the protocol, device and module ids', () async {
      final channel = _FakeChannel();
      final session = _session(channel, operations: [_scanOp(), _pingOp()]);
      addTearDown(session.close);

      await session.handleLine(_line({'v': 1, 'id': '1', 'type': 'hello'}));
      await _settle();

      final reply = channel.messages.single;
      expect(reply['id'], '1');
      expect(reply['type'], 'hello');
      expect(reply['protocol'], 'dry-devil-control');
      expect(reply['version'], 1);
      expect(reply['device'], Platform.localHostname);
      expect(reply['modules'], ['nmap', 'system']);
    });

    test('catalog serializes the registered modules', () async {
      final channel = _FakeChannel();
      final session = _session(channel, operations: [_scanOp(), _pingOp()]);
      addTearDown(session.close);

      await session.handleLine(_line({'v': 1, 'id': '2', 'type': 'catalog'}));
      await _settle();

      final reply = channel.messages.single;
      expect(reply['type'], 'catalog');
      final modules = reply['modules'] as List;
      expect(modules.map((module) => (module as Map)['id']), [
        'nmap',
        'system',
      ]);
      final scan = (modules.first as Map)['actions'] as List;
      expect((scan.first as Map)['id'], 'scan');
    });

    test('ping answers pong', () async {
      final channel = _FakeChannel();
      final session = _session(channel);
      addTearDown(session.close);

      await session.handleLine(_line({'v': 1, 'id': '5', 'type': 'ping'}));
      await _settle();

      expect(channel.messages.single, {'v': 1, 'id': '5', 'type': 'pong'});
    });

    test('execute streams output, progress, result and UI events', () async {
      final bus = _RecordingBus();
      final operation = _scanOp(
        handler: (context) async {
          expect(context.impactUi, isTrue);
          expect(context.arguments.string('target').valueOrNull, '10.0.0.0/24');
          context.emitOutput('stdout', 'hola\n');
          context.emitProgress(40, 'mitad');
          context.emitProgress(60, null);
          return const Success<Map<String, dynamic>>({
            'exitCode': 7,
            'hosts': 2,
          });
        },
      );
      final channel = _FakeChannel();
      final session = _session(channel, operations: [operation], uiBus: bus);
      addTearDown(session.close);

      await session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
          'arguments': {'target': '10.0.0.0/24'},
          'impactUi': true,
        }),
      );
      await _settle();

      final messages = channel.messages;
      expect(messages.map((message) => message['type']), [
        'accepted',
        'output',
        'progress',
        'progress',
        'result',
      ]);
      expect(messages[1]['stream'], 'stdout');
      expect(messages[1]['data'], 'hola\n');
      expect(messages[2]['percent'], 40);
      expect(messages[2]['message'], 'mitad');
      expect(messages[3].containsKey('message'), isFalse);
      expect(messages[4]['status'], 'ok');
      expect(messages[4]['exitCode'], 7);
      expect(messages[4]['data'], {'hosts': 2});

      // emitOutput emits one output event; each emitProgress (with and
      // without a message) also emits an output event: 3 in total.
      expect(bus.published.map((event) => event.phase), [
        OperationUiPhase.started,
        OperationUiPhase.output,
        OperationUiPhase.output,
        OperationUiPhase.output,
        OperationUiPhase.finished,
      ]);
      expect(bus.published.last.data, 'ok');
    });

    test('execute defaults exitCode to zero when absent', () async {
      final channel = _FakeChannel();
      final session = _session(
        channel,
        operations: [
          _scanOp(
            handler: (context) async =>
                const Success<Map<String, dynamic>>({'value': 1}),
          ),
        ],
      );
      addTearDown(session.close);

      await session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
        }),
      );
      await _settle();

      final result = channel.messages.last;
      expect(result['type'], 'result');
      expect(result['exitCode'], 0);
      expect(result['data'], {'value': 1});
    });

    test('execute rejects an unknown operation', () async {
      final channel = _FakeChannel();
      final session = _session(channel, operations: [_scanOp()]);
      addTearDown(session.close);

      await session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'missing',
        }),
      );
      await _settle();

      final reply = channel.messages.single;
      expect(reply['type'], 'error');
      expect(reply['code'], 'not_found');
    });

    test('execute requires module and action', () async {
      final channel = _FakeChannel();
      final session = _session(channel, operations: [_scanOp()]);
      addTearDown(session.close);

      await session.handleLine(_line({'v': 1, 'id': '3', 'type': 'execute'}));
      await _settle();

      final reply = channel.messages.single;
      expect(reply['code'], 'invalid_operation');
    });

    test('execute validates the arguments container', () async {
      final channel = _FakeChannel();
      final session = _session(channel, operations: [_scanOp()]);
      addTearDown(session.close);

      await session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
          'arguments': 'invalid',
        }),
      );
      await _settle();

      expect(channel.messages.single['code'], 'invalid_argument:arguments');
    });

    test('execute reports busy while another operation runs', () async {
      final completer = Completer<Result<Map<String, dynamic>>>();
      final operation = _scanOp(handler: (context) => completer.future);
      final channel = _FakeChannel();
      final session = _session(channel, operations: [operation]);
      addTearDown(session.close);

      final running = session.handleLine(
        _line({
          'v': 1,
          'id': '1',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
        }),
      );
      await _waitFor(
        () => channel.messages.any((message) => message['type'] == 'accepted'),
      );

      await session.handleLine(
        _line({
          'v': 1,
          'id': '2',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
        }),
      );
      await _waitFor(
        () => channel.messages.any((message) => message['id'] == '2'),
      );
      final busy = channel.messages.firstWhere(
        (message) => message['id'] == '2',
      );
      expect(busy['type'], 'error');
      expect(busy['code'], 'busy');

      await session.handleLine(
        _line({'v': 1, 'id': '4', 'type': 'cancel', 'target': '999'}),
      );
      await _waitFor(
        () => channel.messages.any((message) => message['id'] == '4'),
      );
      final notFound = channel.messages.firstWhere(
        (message) => message['id'] == '4',
      );
      expect(notFound['code'], 'not_found');

      completer.complete(const Success<Map<String, dynamic>>({'exitCode': 0}));
      await running;
      await _settle();
      expect(channel.messages.last['type'], 'result');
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
      final channel = _FakeChannel();
      final session = _session(channel, operations: [operation]);
      addTearDown(session.close);

      final running = session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
        }),
      );
      await _waitFor(
        () => channel.messages.any((message) => message['type'] == 'accepted'),
      );

      await session.handleLine(
        _line({'v': 1, 'id': '4', 'type': 'cancel', 'target': '3'}),
      );
      await _settle();
      final cancelled = channel.messages.firstWhere(
        (message) => message['type'] == 'cancelled',
      );
      expect(cancelled['target'], '3');
      expect(operation.cancelCalls, 1);

      await running;
      await _settle();
      expect(channel.messages.last['type'], 'result');
    });

    test('cancel without an active operation reports not_found', () async {
      final channel = _FakeChannel();
      final session = _session(channel, operations: [_scanOp()]);
      addTearDown(session.close);

      await session.handleLine(
        _line({'v': 1, 'id': '4', 'type': 'cancel', 'target': '3'}),
      );
      await _settle();

      expect(channel.messages.single['code'], 'not_found');
    });

    test('invalid json reports invalid_message with an empty id', () async {
      final channel = _FakeChannel();
      final session = _session(channel);
      addTearDown(session.close);

      await session.handleLine('not-json');
      await _settle();

      final broken = channel.messages.single;
      expect(broken['type'], 'error');
      expect(broken['code'], 'invalid_message');
      expect(broken['id'], '');
    });

    test(
      'missing envelope fields report invalid_message keeping the id',
      () async {
        final channel = _FakeChannel();
        final session = _session(channel);
        addTearDown(session.close);

        await session.handleLine(_line({'id': 'abc'}));
        await _settle();
        expect(channel.messages.single['id'], 'abc');
        expect(channel.messages.single['code'], 'invalid_message');

        await session.handleLine(_line({'id': 5, 'type': 'ping'}));
        await _settle();
        expect(channel.messages.last['id'], '');
      },
    );

    test('unknown message types report invalid_message', () async {
      final channel = _FakeChannel();
      final session = _session(channel);
      addTearDown(session.close);

      await session.handleLine(_line({'v': 1, 'id': 'x', 'type': 'unknown'}));
      await _settle();

      final reply = channel.messages.single;
      expect(reply['type'], 'error');
      expect(reply['code'], 'invalid_message');
      expect(reply['id'], 'x');
    });

    test('execute forwards the AppError code on failure', () async {
      final channel = _FakeChannel();
      final session = _session(
        channel,
        operations: [
          _scanOp(
            handler: (context) async =>
                const Failure<Map<String, dynamic>>(CouldNotExecute('boom')),
          ),
        ],
      );
      addTearDown(session.close);

      await session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
        }),
      );
      await _settle();

      final reply = channel.messages.last;
      expect(reply['type'], 'error');
      expect(reply['code'], 'boom');
      expect(reply['message'], 'boom');
    });

    test('execute normalizes an unexpected exception', () async {
      final channel = _FakeChannel();
      final session = _session(
        channel,
        operations: [
          _scanOp(handler: (context) async => throw StateError('boom')),
        ],
      );
      addTearDown(session.close);

      await session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
        }),
      );
      await _settle();

      final reply = channel.messages.last;
      expect(reply['code'], 'unexpected_error');
      expect(reply['message'], contains('boom'));
    });

    test('close cancels the active operation and suppresses writes', () async {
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
      final channel = _FakeChannel();
      final session = _session(channel, operations: [operation]);

      final running = session.handleLine(
        _line({
          'v': 1,
          'id': '3',
          'type': 'execute',
          'module': 'nmap',
          'action': 'scan',
        }),
      );
      await _waitFor(
        () => channel.messages.any((message) => message['type'] == 'accepted'),
      );

      await session.close();
      expect(operation.cancelCalls, 1);
      expect(channel.closed, isTrue);

      await session.close();
      await running;
      await _settle();
      expect(
        channel.messages.any((message) => message['type'] == 'result'),
        isFalse,
      );

      final written = channel.written.length;
      await session.handleLine(_line({'v': 1, 'id': '9', 'type': 'ping'}));
      await _settle();
      expect(channel.written.length, written);
    });

    test('close swallows channel close failures', () async {
      final channel = _FakeChannel()..failClose = true;
      final session = _session(channel);

      await session.close();

      expect(channel.closed, isTrue);
    });
  });
}
