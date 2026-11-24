import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/tls/i_tls_certificate_provider.dart';
import 'package:dry_devil/modules/control_api/codec/ndjson_codec.dart';
import 'package:dry_devil/modules/control_api/services/control_http/i_control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_input.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_output.dart';
import 'package:dry_devil/modules/control_api/services/control_session/control_session.dart';
import 'package:dry_devil/modules/control_api/services/control_session/i_control_line_channel.dart';
import 'package:dry_devil/modules/control_api/services/control_trust/i_control_trust_gate.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/i_artifact_transfer_service.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';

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
    IArtifactTransferService? artifacts,
    IControlTrustGate? trustGate,
  }) : _codec = codec,
       _registry = registry,
       _uiBus = uiBus,
       _tlsProvider = tlsProvider,
       _remoteUi = remoteUi,
       _artifacts = artifacts,
       _trustGate = trustGate;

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
  final IArtifactTransferService? _artifacts;
  final IControlTrustGate? _trustGate;

  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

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
      // Con gate de confianza, las rutas NDJSON se autentican con el
      // handshake Ed25519 firmado y no con el token compartido; un rechazo de
      // dispositivo lo resuelve la sesión tras 3 fallos. `artifacts` conserva
      // el token tal cual.
      final signedHandshake =
          _trustGate != null &&
          (path == _controlPath || path == _webSocketPath);
      if (!signedHandshake) {
        unawaited(
          _sendJsonError(
            request.response,
            HttpStatus.unauthorized,
            'unauthorized',
          ),
        );
        return;
      }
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

    final segments = request.uri.pathSegments;
    if (_isArtifactRoute(segments)) {
      unawaited(_handleArtifacts(request, segments));
      return;
    }

    unawaited(
      _sendJsonError(request.response, HttpStatus.notFound, 'not_found'),
    );
  }

  bool _isArtifactRoute(List<String> segments) {
    return segments.length >= 2 &&
        segments[0] == 'v1' &&
        segments[1] == 'artifacts';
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
      artifacts: _artifacts,
      trustGate: _trustGate,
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
      final bodyClosed = Completer<void>();
      final subscription = lines.listen(
        (line) => pending.add(session.handleLine(line)),
        onError: (Object _) {
          if (!bodyClosed.isCompleted) bodyClosed.complete();
        },
        onDone: () {
          if (!bodyClosed.isCompleted) bodyClosed.complete();
        },
        cancelOnError: false,
      );
      // Si el handshake no termina, `ControlSession` cierra la sesión aunque
      // el cliente mantenga abierto el request body: liberamos el slot.
      await Future.any(<Future<void>>[bodyClosed.future, session.done]);
      await subscription.cancel();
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
        artifacts: _artifacts,
        trustGate: _trustGate,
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
      await Future.any(<Future<void>>[closed.future, session.done]);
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

  Future<void> _handleArtifacts(
    HttpRequest request,
    List<String> segments,
  ) async {
    final artifacts = _artifacts;
    if (artifacts == null) {
      await _sendArtifactError(
        request.response,
        HttpStatus.serviceUnavailable,
        'artifact_unavailable',
      );
      return;
    }

    if (segments.length == 2) {
      switch (request.method) {
        case 'GET':
          await _listArtifacts(artifacts, request.response);
          return;
        case 'POST':
          await _uploadArtifact(artifacts, request);
          return;
      }
    } else if (segments.length == 3) {
      final id = segments[2].trim();
      if (id.isNotEmpty) {
        switch (request.method) {
          case 'HEAD':
            await _headArtifact(artifacts, request.response, id);
            return;
          case 'GET':
            await _getArtifact(artifacts, request, id);
            return;
        }
      }
    }

    await _sendArtifactError(
      request.response,
      HttpStatus.notFound,
      'not_found',
    );
  }

  Future<void> _listArtifacts(
    IArtifactTransferService artifacts,
    HttpResponse response,
  ) async {
    final result = await artifacts.list();
    switch (result) {
      case Success<List<ArtifactDescriptor>>(:final value):
        await _sendJson(response, HttpStatus.ok, {
          'artifacts': [for (final item in value) item.toJson()],
        });
      case Failure<List<ArtifactDescriptor>>(:final error):
        await _sendArtifactFailure(response, error);
    }
  }

  Future<void> _headArtifact(
    IArtifactTransferService artifacts,
    HttpResponse response,
    String id,
  ) async {
    final result = await artifacts.list();
    if (result is Failure<List<ArtifactDescriptor>>) {
      await _sendArtifactFailure(response, result.error);
      return;
    }
    ArtifactDescriptor? descriptor;
    for (final item in (result as Success<List<ArtifactDescriptor>>).value) {
      if (item.id == id) {
        descriptor = item;
        break;
      }
    }
    final found = descriptor;
    if (found == null) {
      await _sendArtifactError(
        response,
        HttpStatus.notFound,
        'artifact_not_found',
      );
      return;
    }

    _writeArtifactHeaders(response, found);
    response.contentLength = found.size;
    await response.close();
  }

  Future<void> _getArtifact(
    IArtifactTransferService artifacts,
    HttpRequest request,
    String id,
  ) async {
    final opened = await artifacts.openDownload(id);
    if (opened is Failure<DownloadHandle>) {
      await _sendArtifactFailure(request.response, opened.error);
      return;
    }
    final handle = (opened as Success<DownloadHandle>).value;
    final response = request.response;
    _writeArtifactHeaders(response, handle.descriptor);
    response.contentLength = handle.descriptor.size;
    response.bufferOutput = false;

    try {
      for (var index = 0; index < handle.totalChunks; index++) {
        final chunk = await artifacts.readChunk(handle.transferId, index);
        if (chunk is Failure<List<int>>) {
          await artifacts.abort(handle.transferId);
          await response.close();
          return;
        }
        response.add((chunk as Success<List<int>>).value);
      }
      await response.close();
      await artifacts.abort(handle.transferId);
    } catch (_) {
      await artifacts.abort(handle.transferId);
      try {
        await response.close();
      } catch (_) {
        // Las cabeceras ya se enviaron; no hay forma de cambiar el estado.
      }
    }
  }

  Future<void> _uploadArtifact(
    IArtifactTransferService artifacts,
    HttpRequest request,
  ) async {
    final name = _safeArtifactName(request.uri.queryParameters['name'] ?? '');
    final sha256 = request.headers.value('X-Dd-Sha256')?.trim().toLowerCase();
    final size = request.contentLength;

    if (sha256 == null ||
        sha256.isEmpty ||
        size < 0 ||
        !_sha256Pattern.hasMatch(sha256)) {
      await _drainRequest(request);
      await _sendArtifactError(
        request.response,
        HttpStatus.badRequest,
        'invalid_argument',
      );
      return;
    }
    if (size > artifactMaxBytes) {
      await _drainRequest(request);
      await _sendArtifactError(
        request.response,
        HttpStatus.requestEntityTooLarge,
        'sharing_bundle_too_large',
      );
      return;
    }

    final begun = await artifacts.beginUpload(
      name: name,
      size: size,
      sha256: sha256,
    );
    if (begun is Failure<UploadHandle>) {
      await _drainRequest(request);
      await _sendArtifactFailure(request.response, begun.error);
      return;
    }
    final handle = (begun as Success<UploadHandle>).value;

    final residual = BytesBuilder(copy: false);
    var index = 0;
    AppError? failure;
    try {
      await for (final chunk in request.timeout(const Duration(seconds: 30))) {
        var offset = 0;
        while (offset < chunk.length) {
          if (residual.length == artifactChunkSize) {
            final appended = await artifacts.appendChunk(
              handle.transferId,
              index,
              residual.takeBytes(),
            );
            if (appended is Failure<void>) {
              failure = appended.error;
              break;
            }
            index++;
          }
          final room = artifactChunkSize - residual.length;
          final remaining = chunk.length - offset;
          final take = min(room, remaining);
          residual.add(chunk.sublist(offset, offset + take));
          offset += take;
        }
        if (failure != null) break;
      }
      if (failure == null && residual.length > 0) {
        final appended = await artifacts.appendChunk(
          handle.transferId,
          index,
          residual.takeBytes(),
        );
        if (appended is Failure<void>) failure = appended.error;
      }
    } catch (_) {
      failure = const CouldNotExecute('artifact_write_failed');
    }

    if (failure != null) {
      await artifacts.abort(handle.transferId);
      await _drainRequest(request);
      await _sendArtifactFailure(request.response, failure);
      return;
    }

    final finished = await artifacts.finishUpload(handle.transferId);
    switch (finished) {
      case Success<ArtifactDescriptor>(:final value):
        await _sendJson(request.response, HttpStatus.ok, value.toJson());
      case Failure<ArtifactDescriptor>(:final error):
        await _sendArtifactFailure(request.response, error);
    }
  }

  void _writeArtifactHeaders(
    HttpResponse response,
    ArtifactDescriptor descriptor,
  ) {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.binary;
    response.headers.set('X-Dd-Sha256', descriptor.sha256);
    response.headers.set(
      'X-Dd-CreatedAt',
      descriptor.createdAt.toUtc().toIso8601String(),
    );
    response.headers.set(
      'content-disposition',
      'attachment; filename="${_headerSafe(descriptor.name)}"',
    );
  }

  Future<void> _drainRequest(HttpRequest request) async {
    try {
      await request.drain<void>();
    } catch (_) {
      // El body pudo cortarse; la respuesta de error ya está decidida.
    }
  }

  /// Sanea el nombre de la subida: último segmento, sin `..` ni separadores.
  static String _safeArtifactName(String raw) {
    final base = raw.split(RegExp(r'[/\\]')).last.trim();
    var cleaned = base
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll('..', '_');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '_') {
      cleaned = 'bundle';
    }
    if (!cleaned.toLowerCase().endsWith('.ddshare')) {
      cleaned = '$cleaned.ddshare';
    }
    if (cleaned.toLowerCase() == '.ddshare') cleaned = 'bundle.ddshare';
    if (cleaned.length > 180) {
      final stem = cleaned.substring(0, cleaned.length - 8);
      cleaned = '${stem.substring(0, 160)}.ddshare';
    }
    return cleaned;
  }

  static String _headerSafe(String name) {
    return name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  Future<void> _sendJson(HttpResponse response, int status, Object body) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> _sendArtifactFailure(
    HttpResponse response,
    AppError error,
  ) async {
    final int status;
    final String code;
    if (error is NotFound) {
      status = HttpStatus.notFound;
      code = 'artifact_not_found';
    } else if (error is InvalidOperation && error.code == 'artifact_busy') {
      status = HttpStatus.conflict;
      code = 'artifact_busy';
    } else if (error is InvalidOperation &&
        error.code == 'artifact_invalid_size') {
      status = HttpStatus.requestEntityTooLarge;
      code = 'sharing_bundle_too_large';
    } else if (error is CouldNotExecute &&
        error.code == 'sharing_bundle_corrupt') {
      status = HttpStatus.badRequest;
      code = 'invalid_argument';
    } else if (error is InvalidOperation) {
      status = HttpStatus.badRequest;
      code = 'invalid_argument';
    } else {
      status = HttpStatus.internalServerError;
      code = error.code;
    }
    await _sendArtifactError(response, status, code);
  }

  Future<void> _sendArtifactError(
    HttpResponse response,
    int status,
    String code,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(
      jsonEncode({
        'v': 1,
        'type': 'error',
        'code': code,
        'message': code,
        'error': code,
      }),
    );
    await response.close();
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
