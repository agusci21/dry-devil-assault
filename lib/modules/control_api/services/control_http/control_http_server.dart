import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/tls/i_tls_certificate_provider.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/services/control_http/i_control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_input.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_output.dart';
import 'package:dry_devil/modules/control_api/services/control_session/control_session.dart';
import 'package:dry_devil/modules/control_api/services/control_session/i_control_line_channel.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';

/// HTTP + WebSocket adapter for the v1 NDJSON control protocol.
///
/// The adapter only performs authentication, routing and framing. Every
/// protocol message is delegated to a [ControlSession], so HTTP, WebSocket and
/// the TCP [ControlServer] share the exact same state machine.
final class ControlHttpServer implements IControlHttpServer {
  ControlHttpServer({
    required NdjsonCodec codec,
    required IOperationRegistry registry,
    required IOperationUiBus uiBus,
    required ITlsCertificateProvider tlsProvider,
    IRemoteUiService? remoteUi,
  }) : _codec = codec,
       _registry = registry,
       _uiBus = uiBus,
       _tlsProvider = tlsProvider,
       _remoteUi = remoteUi;

  static const _healthPath = '/v1/health';
  static const _controlPath = '/v1/control';
  static const _webSocketPath = '/v1/control/ws';

  static final ContentType _ndjsonContentType = ContentType(
    'application',
    'x-ndjson',
    charset: 'utf-8',
  );

  final NdjsonCodec _codec;
  final IOperationRegistry _registry;
  final IOperationUiBus _uiBus;
  final ITlsCertificateProvider _tlsProvider;
  final IRemoteUiService? _remoteUi;

  HttpServer? _server;
  int? _port;
  String? _scheme;
  bool _tls = false;
  bool _requireAuth = false;
  String _token = '';
  _ActiveClient? _active;
  int _sessionCounter = 0;

  @override
  bool get isRunning => _server != null;

  @override
  int? get port => _port;

  @override
  String? get scheme => _scheme;

  @override
  Future<StartControlHttpOutput> start(StartControlHttpInput input) async {
    final running = _server;
    if (running != null) {
      return StartControlHttpSuccess(port: running.port, scheme: _scheme!);
    }

    try {
      final HttpServer server;
      if (input.useTls) {
        final loaded = await _tlsProvider.load(directory: input.tlsDirectory);
        switch (loaded) {
          case Failure<SecurityContext>(:final error):
            return StartControlHttpFailed(error);
          case Success<SecurityContext>(:final value):
            server = await HttpServer.bindSecure(
              input.bindAddress,
              input.port,
              value,
            );
        }
      } else {
        server = await HttpServer.bind(input.bindAddress, input.port);
      }

      _server = server;
      _port = server.port;
      _tls = input.useTls;
      _scheme = input.useTls ? 'https' : 'http';
      _requireAuth = input.requireAuth;
      _token = input.token;
      server.listen(_accept);
      return StartControlHttpSuccess(port: server.port, scheme: _scheme!);
    } catch (error) {
      return StartControlHttpFailed(
        CouldNotExecute('control_http_start_failed', details: '$error'),
      );
    }
  }

  @override
  Future<void> stop() async {
    final server = _server;
    _server = null;
    _port = null;
    _scheme = null;
    _tls = false;
    final active = _active;
    _active = null;
    if (server != null) {
      await server.close(force: true);
    }
    await active?.session?.close();
  }

  void _accept(HttpRequest request) {
    final path = request.uri.path;
    if (request.method == 'GET' && path == _healthPath) {
      unawaited(_sendHealth(request.response));
      return;
    }

    if (!_isAuthorized(request)) {
      unawaited(
        _sendJsonError(
          request.response,
          HttpStatus.unauthorized,
          'unauthorized',
        ),
      );
      return;
    }

    if (request.method == 'GET' &&
        path == _webSocketPath &&
        WebSocketTransformer.isUpgradeRequest(request)) {
      unawaited(_handleWebSocket(request));
      return;
    }

    if (request.method == 'POST' && path == _controlPath) {
      unawaited(_handlePost(request));
      return;
    }

    unawaited(
      _sendJsonError(request.response, HttpStatus.notFound, 'not_found'),
    );
  }

  bool _isAuthorized(HttpRequest request) {
    if (!_requireAuth) return true;
    final token = _token;
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header == 'Bearer $token') return true;
    final queryToken = request.uri.queryParameters['token'];
    return queryToken != null && queryToken == token;
  }

  Future<void> _handlePost(HttpRequest request) async {
    final client = _reserve();
    if (client == null) {
      unawaited(
        _sendNdjsonError(request.response, HttpStatus.conflict, 'busy'),
      );
      return;
    }

    final session = ControlSession(
      codec: _codec,
      registry: _registry,
      uiBus: _uiBus,
      channel: _HttpResponseLineChannel(request.response),
      sessionId: 'http-${++_sessionCounter}',
      remoteUi: _remoteUi,
    );
    client.session = session;

    try {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = _ndjsonContentType;
      request.response.bufferOutput = false;
      final lines = request
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      // Drain the request body before waiting on any operation: the HTTP layer
      // does not push the response body until the request stream is consumed.
      // Lines are still dispatched concurrently so a `cancel` can overtake an
      // `execute`, exactly like the TCP transport.
      final pending = <Future<void>>[];
      await for (final line in lines) {
        pending.add(session.handleLine(line));
      }
      await Future.wait(pending);
    } catch (_) {
      return;
    } finally {
      await session.close();
      _release(client);
    }
  }

  Future<void> _handleWebSocket(HttpRequest request) async {
    final client = _reserve();
    if (client == null) {
      unawaited(
        _sendNdjsonError(request.response, HttpStatus.conflict, 'busy'),
      );
      return;
    }

    try {
      final socket = await WebSocketTransformer.upgrade(request);
      final session = ControlSession(
        codec: _codec,
        registry: _registry,
        uiBus: _uiBus,
        channel: _WebSocketLineChannel(socket),
        sessionId: 'http-${++_sessionCounter}',
        remoteUi: _remoteUi,
      );
      client.session = session;

      final closed = Completer<void>();
      final subscription = socket.listen(
        (data) {
          if (data is String) unawaited(session.handleLine(data));
        },
        onError: (Object _) {
          if (!closed.isCompleted) closed.complete();
        },
        onDone: () {
          if (!closed.isCompleted) closed.complete();
        },
      );
      await closed.future;
      await subscription.cancel();
    } finally {
      await client.session?.close();
      _release(client);
    }
  }

  _ActiveClient? _reserve() {
    if (_active != null) return null;
    final client = _ActiveClient();
    _active = client;
    return client;
  }

  void _release(_ActiveClient client) {
    if (identical(_active, client)) _active = null;
  }

  Future<void> _sendHealth(HttpResponse response) async {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.json;
    response.write(
      jsonEncode({
        'status': 'ok',
        'service': 'dry-devil-control',
        'version': 1,
        'tls': _tls,
      }),
    );
    await response.close();
  }

  Future<void> _sendJsonError(
    HttpResponse response,
    int status,
    String code,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(
      jsonEncode({'v': 1, 'type': 'error', 'code': code, 'message': code}),
    );
    await response.close();
  }

  Future<void> _sendNdjsonError(
    HttpResponse response,
    int status,
    String code,
  ) async {
    response.statusCode = status;
    response.headers.contentType = _ndjsonContentType;
    response.write(
      '${jsonEncode({'v': 1, 'type': 'error', 'code': code, 'message': code})}\n',
    );
    await response.close();
  }
}

/// Slot for the single control client allowed across every transport.
final class _ActiveClient {
  ControlSession? session;
}

/// HTTP body channel: every line becomes a chunk of the NDJSON response.
final class _HttpResponseLineChannel implements IControlLineChannel {
  _HttpResponseLineChannel(this._response);

  final HttpResponse _response;
  bool _closed = false;

  @override
  Future<void> sendLine(String line) async {
    if (_closed) return;
    _response.write(line);
    await _response.flush();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _response.close();
  }
}

/// WebSocket channel: one text frame per NDJSON line.
final class _WebSocketLineChannel implements IControlLineChannel {
  _WebSocketLineChannel(this._socket);

  final WebSocket _socket;
  bool _closed = false;

  @override
  Future<void> sendLine(String line) async {
    if (_closed) return;
    _socket.add(line);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _socket.close();
  }
}
