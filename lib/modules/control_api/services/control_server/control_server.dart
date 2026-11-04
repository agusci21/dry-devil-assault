import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/entities/control_envelope.dart';
import 'package:dry_devil/modules/control_api/services/control_server/i_control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_input.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';

/// TCP server that speaks the v1 NDJSON control protocol.
///
/// Each client connection processes its own lines and allows at most one
/// operation in flight. Writes are queued per connection so a live `output`
/// chunk can never interleave with a `result` line.
final class ControlServer implements IControlServer {
  ControlServer({
    required NdjsonCodec codec,
    required IOperationRegistry registry,
    required IOperationUiBus uiBus,
    required StartControlServerInput input,
  }) : _codec = codec,
       _registry = registry,
       _uiBus = uiBus,
       _input = input;

  final NdjsonCodec _codec;
  final IOperationRegistry _registry;
  final IOperationUiBus _uiBus;
  final StartControlServerInput _input;

  final Set<_ClientConnection> _clients = {};
  ServerSocket? _server;
  int? _port;

  @override
  bool get isRunning => _server != null;

  @override
  int? get port => _port;

  @override
  Future<StartControlServerOutput> start() async {
    final running = _server;
    if (running != null) {
      return StartControlServerSuccess(running.port);
    }

    try {
      final server = await ServerSocket.bind(_input.address, _input.port);
      _server = server;
      _port = server.port;
      server.listen(_accept);
      return StartControlServerSuccess(server.port);
    } catch (_) {
      return const StartControlServerFailed(
        CouldNotExecute('control_bind_failed'),
      );
    }
  }

  @override
  Future<void> stop() async {
    final server = _server;
    _server = null;
    _port = null;
    final clients = List<_ClientConnection>.of(_clients);
    _clients.clear();
    if (server != null) {
      await server.close();
    }
    await Future.wait([for (final client in clients) client.close()]);
  }

  void _accept(Socket socket) {
    final client = _ClientConnection(
      socket: socket,
      codec: _codec,
      registry: _registry,
      uiBus: _uiBus,
    );
    _clients.add(client);
    unawaited(
      client.run().whenComplete(() {
        _clients.remove(client);
      }),
    );
  }
}

/// One accepted socket and its per-connection state.
final class _ClientConnection {
  _ClientConnection({
    required Socket socket,
    required NdjsonCodec codec,
    required IOperationRegistry registry,
    required IOperationUiBus uiBus,
  }) : _socket = socket,
       _codec = codec,
       _registry = registry,
       _uiBus = uiBus;

  final Socket _socket;
  final NdjsonCodec _codec;
  final IOperationRegistry _registry;
  final IOperationUiBus _uiBus;

  Future<void> _writeQueue = Future<void>.value();
  bool _closing = false;
  _ActiveOperation? _active;

  Future<void> run() async {
    try {
      final lines = _socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        unawaited(_handleLine(line));
      }
    } catch (_) {
      return;
    } finally {
      await close();
    }
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    final active = _active;
    _active = null;
    active?.operation.cancel();

    await _ignore(_writeQueue);
    await _ignore(_socket.flush());
    await _ignore(_socket.close());
  }

  Future<void> _handleLine(String line) async {
    final decoded = _codec.decodeLine(line);
    if (decoded is Failure<ControlEnvelope>) {
      _sendError(_messageId(line), const InvalidOperation('invalid_message'));
      return;
    }

    final message = (decoded as Success<ControlEnvelope>).value;
    switch (message.type) {
      case 'hello':
        _sendHello(message);
      case 'catalog':
        _sendCatalog(message);
      case 'ping':
        _send(ControlEnvelope(id: message.id, type: 'pong'));
      case 'execute':
        await _handleExecute(message);
      case 'cancel':
        _handleCancel(message);
      default:
        _sendError(message.id, const InvalidOperation('invalid_message'));
    }
  }

  Future<void> _handleExecute(ControlEnvelope message) async {
    final module = message.payload['module'];
    final action = message.payload['action'];
    if (module is! String ||
        action is! String ||
        module.isEmpty ||
        action.isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_operation'));
      return;
    }

    final operation = _registry.find(module, action);
    if (operation == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }

    final rawArguments = message.payload['arguments'];
    if (rawArguments != null && rawArguments is! Map) {
      _sendError(
        message.id,
        const InvalidOperation('invalid_argument:arguments'),
      );
      return;
    }

    if (_active != null) {
      _sendError(message.id, const CouldNotExecute('busy'));
      return;
    }

    final arguments = rawArguments == null
        ? const <String, dynamic>{}
        : Map<String, dynamic>.from(rawArguments);
    final impactUi = message.payload['impactUi'] == true;
    final current = _ActiveOperation(id: message.id, operation: operation);
    _active = current;

    _send(ControlEnvelope(id: message.id, type: 'accepted'));
    _publish(impactUi, module, action, OperationUiPhase.started, null);

    final context = ControlOperationContext(
      arguments: ControlArguments(arguments),
      impactUi: impactUi,
      emitOutput: (stream, data) {
        _send(
          ControlEnvelope(
            id: message.id,
            type: 'output',
            payload: {'stream': stream, 'data': data},
          ),
        );
        _publish(impactUi, module, action, OperationUiPhase.output, data);
      },
      emitProgress: (percent, text) {
        final payload = <String, dynamic>{'percent': percent};
        if (text != null) payload['message'] = text;
        _send(
          ControlEnvelope(id: message.id, type: 'progress', payload: payload),
        );
        _publish(impactUi, module, action, OperationUiPhase.output, text);
      },
    );

    try {
      final result = await _run(operation, context);
      switch (result) {
        case Success<Map<String, dynamic>>(:final value):
          final rawExitCode = value['exitCode'];
          final exitCode = rawExitCode is int ? rawExitCode : 0;
          final data = Map<String, dynamic>.from(value)..remove('exitCode');
          _send(
            ControlEnvelope(
              id: message.id,
              type: 'result',
              payload: {'status': 'ok', 'exitCode': exitCode, 'data': data},
            ),
          );
          _publish(impactUi, module, action, OperationUiPhase.finished, 'ok');
        case Failure<Map<String, dynamic>>(:final error):
          _sendError(message.id, error);
          _publish(
            impactUi,
            module,
            action,
            OperationUiPhase.finished,
            error.code,
          );
      }
    } finally {
      if (identical(_active, current)) _active = null;
    }
  }

  void _handleCancel(ControlEnvelope message) {
    final target = message.payload['target'];
    final active = _active;
    if (target is String && active != null && active.id == target) {
      active.operation.cancel();
      _send(
        ControlEnvelope(
          id: message.id,
          type: 'cancelled',
          payload: {'target': target},
        ),
      );
      return;
    }
    _sendError(message.id, const NotFound('not_found'));
  }

  Future<Result<Map<String, dynamic>>> _run(
    IControlOperation operation,
    ControlOperationContext context,
  ) async {
    try {
      return await operation.execute(context);
    } catch (error) {
      return Failure(UnexpectedError('$error'));
    }
  }

  void _sendHello(ControlEnvelope message) {
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'hello',
        payload: {
          'protocol': 'dry-devil-control',
          'version': 1,
          'device': Platform.localHostname,
          'modules': [for (final module in _registry.catalog()) module.id],
        },
      ),
    );
  }

  void _sendCatalog(ControlEnvelope message) {
    _send(
      ControlEnvelope(
        id: message.id,
        type: 'catalog',
        payload: {
          'modules': [
            for (final module in _registry.catalog()) module.toJson(),
          ],
        },
      ),
    );
  }

  void _sendError(String id, AppError error) {
    _send(
      ControlEnvelope(
        id: id,
        type: 'error',
        payload: {'code': error.code, 'message': error.message},
      ),
    );
  }

  void _publish(
    bool impactUi,
    String module,
    String action,
    OperationUiPhase phase,
    String? data,
  ) {
    if (!impactUi) return;
    _uiBus.publish(
      OperationUiEvent(
        module: module,
        action: action,
        phase: phase,
        data: data,
      ),
    );
  }

  void _send(ControlEnvelope envelope) {
    if (_closing) return;
    final line = _codec.encode(envelope);
    _writeQueue = _writeQueue.then((_) async {
      _socket.add(utf8.encode(line));
      await _socket.flush();
    });
  }

  String _messageId(String line) {
    final decoded = _codec.decodeObject(line);
    if (decoded is Success<Map<String, dynamic>>) {
      final id = decoded.value['id'];
      if (id is String) return id;
    }
    return '';
  }

  Future<void> _ignore<T>(Future<T> future) async {
    try {
      await future;
    } catch (_) {
      return;
    }
  }
}

final class _ActiveOperation {
  const _ActiveOperation({required this.id, required this.operation});

  final String id;
  final IControlOperation operation;
}
