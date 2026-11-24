import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/services/control_server/i_control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_input.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';
import 'package:dry_devil/modules/control_api/services/control_session/control_session.dart';
import 'package:dry_devil/modules/control_api/services/control_session/i_control_line_channel.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/i_control_trust_gate.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/i_artifact_transfer_service.dart';

/// TCP adapter for the v1 NDJSON control protocol.
///
/// It only binds the socket and frames each connection as lines: the protocol
/// state machine lives in [ControlSession], shared with the HTTP and WebSocket
/// transports.
final class ControlServer implements IControlServer {
  ControlServer({
    required NdjsonCodec codec,
    required IOperationRegistry registry,
    required IOperationUiBus uiBus,
    required StartControlServerInput input,
    IRemoteUiService? remoteUi,
    IArtifactTransferService? artifacts,
    IControlTrustGate? trustGate,
  }) : _codec = codec,
       _registry = registry,
       _uiBus = uiBus,
       _input = input,
       _remoteUi = remoteUi,
       _artifacts = artifacts,
       _trustGate = trustGate;

  final NdjsonCodec _codec;
  final IOperationRegistry _registry;
  final IOperationUiBus _uiBus;
  final StartControlServerInput _input;
  final IRemoteUiService? _remoteUi;
  final IArtifactTransferService? _artifacts;
  final IControlTrustGate? _trustGate;

  final Set<_ClientConnection> _clients = {};
  ServerSocket? _server;
  int? _port;
  int _sessionCounter = 0;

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
      sessionId: 'tcp-${++_sessionCounter}',
      remoteUi: _remoteUi,
      artifacts: _artifacts,
      trustGate: _trustGate,
    );
    _clients.add(client);
    unawaited(
      client.run().whenComplete(() {
        _clients.remove(client);
      }),
    );
  }
}

/// One accepted socket: reads lines and delegates every message to its
/// [ControlSession].
final class _ClientConnection {
  _ClientConnection({
    required Socket socket,
    required NdjsonCodec codec,
    required IOperationRegistry registry,
    required IOperationUiBus uiBus,
    required String sessionId,
    IRemoteUiService? remoteUi,
    IArtifactTransferService? artifacts,
    IControlTrustGate? trustGate,
  }) : _socket = socket,
       _session = ControlSession(
         codec: codec,
         registry: registry,
         uiBus: uiBus,
         channel: _SocketLineChannel(socket),
         sessionId: sessionId,
         remoteUi: remoteUi,
         artifacts: artifacts,
         trustGate: trustGate,
       );

  final Socket _socket;
  final ControlSession _session;

  Future<void> run() async {
    try {
      final lines = _socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        unawaited(_session.handleLine(line));
      }
    } catch (_) {
      return;
    } finally {
      await close();
    }
  }

  Future<void> close() => _session.close();
}

/// TCP implementation of [IControlLineChannel].
final class _SocketLineChannel implements IControlLineChannel {
  _SocketLineChannel(this._socket);

  final Socket _socket;

  @override
  Future<void> sendLine(String line) async {
    _socket.add(utf8.encode(line));
    await _socket.flush();
  }

  @override
  Future<void> close() async {
    await _ignore(_socket.flush());
    await _ignore(_socket.close());
  }
}

Future<void> _ignore<T>(Future<T> future) async {
  try {
    await future;
  } catch (_) {
    return;
  }
}
