import 'dart:async';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/entities/control_envelope.dart';
import 'package:dry_devil/modules/control_api/services/control_session/i_control_line_channel.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';

/// Transport-agnostic state machine for the v1 NDJSON control protocol.
///
/// One instance handles one peer: it allows at most one operation in flight
/// and serializes every outgoing line so a live `output` chunk can never
/// interleave with a `result` line. TCP, HTTP and WebSocket adapters only need
/// to feed lines into [handleLine] and provide an [IControlLineChannel].
final class ControlSession {
  ControlSession({
    required NdjsonCodec codec,
    required IOperationRegistry registry,
    required IOperationUiBus uiBus,
    required IControlLineChannel channel,
    this.sessionId = 'local',
    IRemoteUiService? remoteUi,
  }) : _codec = codec,
       _registry = registry,
       _uiBus = uiBus,
       _channel = channel,
       _remoteUi = remoteUi {
    final remoteUi = _remoteUi;
    if (remoteUi != null) {
      _remoteUiSubscription = remoteUi.events
          .where((outbound) => outbound.sessionId == sessionId)
          .listen(_handleRemoteUiOutbound);
    }
  }

  final NdjsonCodec _codec;
  final IOperationRegistry _registry;
  final IOperationUiBus _uiBus;
  final IControlLineChannel _channel;
  final IRemoteUiService? _remoteUi;
  final String sessionId;

  StreamSubscription<UiOutbound>? _remoteUiSubscription;
  Future<void> _writeQueue = Future<void>.value();
  bool _closing = false;
  _ActiveOperation? _active;

  /// Processes one raw NDJSON line and writes the corresponding reply.
  Future<void> handleLine(String line) async {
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
      case 'ui.open':
        await _handleUiOpen(message);
      case 'ui.navigate':
        await _handleUiNavigate(message);
      case 'ui.event':
        await _handleUiEvent(message);
      case 'ui.close':
        _handleUiClose();
      default:
        _sendError(message.id, const InvalidOperation('invalid_message'));
    }
  }

  /// Cancels the active operation, drains pending writes and closes the
  /// transport. Safe to call more than once.
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    final active = _active;
    _active = null;
    active?.operation.cancel();

    await _remoteUiSubscription?.cancel();
    _remoteUiSubscription = null;
    _remoteUi?.close(sessionId);

    await _ignore(_writeQueue);
    await _ignore(_channel.close());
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

  Future<void> _handleUiOpen(ControlEnvelope message) async {
    final remoteUi = _remoteUi;
    if (remoteUi == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }
    final screen = message.payload['screen'];
    if (screen is! String || screen.isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final outcome = await remoteUi.open(sessionId: sessionId, screen: screen);
    _sendUiOutcome(message.id, outcome);
  }

  Future<void> _handleUiNavigate(ControlEnvelope message) async {
    final remoteUi = _remoteUi;
    if (remoteUi == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }
    final target = message.payload['target'];
    if (target is! String || target.isEmpty) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final outcome = await remoteUi.open(sessionId: sessionId, screen: target);
    _sendUiOutcome(message.id, outcome);
  }

  Future<void> _handleUiEvent(ControlEnvelope message) async {
    final remoteUi = _remoteUi;
    if (remoteUi == null) {
      _sendError(message.id, const NotFound('not_found'));
      return;
    }

    final screen = message.payload['screen'];
    final node = message.payload['node'];
    final event = message.payload['event'];
    final revision = message.payload['revision'];
    if (screen is! String ||
        screen.isEmpty ||
        event is! String ||
        event.isEmpty ||
        (node != null && node is! String) ||
        (revision != null && revision is! int)) {
      _sendError(message.id, const InvalidOperation('invalid_message'));
      return;
    }

    final outcome = await remoteUi.event(
      sessionId: sessionId,
      screen: screen,
      event: UiEvent(
        node: node as String?,
        event: event,
        value: message.payload['value'],
      ),
      revision: revision as int?,
      requestId: message.id,
    );
    _sendUiOutcome(message.id, outcome);
  }

  void _handleUiClose() {
    _remoteUi?.close(sessionId);
  }

  void _sendUiOutcome(String id, UiOutcome outcome) {
    final error = outcome.error;
    if (error != null) {
      _sendError(id, error);
      return;
    }
    for (final reply in outcome.replies) {
      _send(
        ControlEnvelope(
          id: id,
          type: reply.type,
          payload: Map<String, dynamic>.from(reply.payload),
        ),
      );
    }
  }

  void _handleRemoteUiOutbound(UiOutbound outbound) {
    _send(
      ControlEnvelope(
        id: outbound.id,
        type: outbound.type,
        payload: Map<String, dynamic>.from(outbound.payload),
      ),
    );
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
    final remoteUi = _remoteUi;
    final payload = <String, dynamic>{
      'protocol': 'dry-devil-control',
      'version': 1,
      'device': Platform.localHostname,
      'modules': [for (final module in _registry.catalog()) module.id],
    };
    if (remoteUi != null) {
      payload['capabilities'] = ['ui'];
      payload['ui'] = {'screens': remoteUi.screenCatalog};
    }
    _send(ControlEnvelope(id: message.id, type: 'hello', payload: payload));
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
      try {
        await _channel.sendLine(line);
      } catch (_) {
        // A broken pipe must not poison the queued writes: without this catch
        // every later reply (hello, ui.screen, ui.patch) would be skipped and
        // the client would look frozen.
      }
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
