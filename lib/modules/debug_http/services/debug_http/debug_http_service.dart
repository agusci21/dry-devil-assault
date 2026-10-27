import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/i_debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/query/read_debug_events_query.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/debug_page_builder.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/i_debug_http_service.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_input.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_output.dart';

Future<HttpServer> _bindDefault(String host, int port) =>
    HttpServer.bind(host, port);

/// Embedded HTTP console backed by the in-memory debug backlog.
///
/// Serves three exact `GET` routes (`/debug`, `/debug/events` and
/// `/debug/events.json`) and nothing else: no files, no auth, no TLS, no CORS.
final class DebugHttpService implements IDebugHttpService {
  DebugHttpService({
    required IDebugEventsRepository repository,
    required IAppLogger logger,
    HttpServerBinder? binder,
    Duration heartbeat = const Duration(seconds: 15),
    int maxClients = 4,
  }) : _repository = repository,
       _logger = logger,
       _binder = binder ?? _bindDefault,
       _heartbeat = heartbeat,
       _maxClients = maxClients;

  final IDebugEventsRepository _repository;
  final IAppLogger _logger;
  final HttpServerBinder _binder;
  final Duration _heartbeat;
  final int _maxClients;

  HttpServer? _server;
  final Set<_SseClient> _clients = <_SseClient>{};
  String _host = '';
  int _port = 0;

  @override
  Future<StartDebugHttpOutput> start(StartDebugHttpInput input) async {
    if (_server != null) {
      return StartDebugHttpSuccess(host: _host, port: _port, reused: true);
    }

    try {
      final server = await _binder(input.host, input.port);
      _server = server;
      _host = input.host;
      _port = server.port;
      server.listen((request) => unawaited(_handleRequest(request)));
      _logger.info(
        'debug_http.started',
        'Servidor de depuración iniciado',
        data: {'host': _host, 'port': _port},
      );
      return StartDebugHttpSuccess(host: _host, port: _port);
    } on SocketException catch (error) {
      // No port fallback on purpose: the configured port is the only one.
      final detail = error.osError?.message ?? error.message;
      _logger.error(
        'debug_http.start_failed',
        'No se pudo abrir el puerto del servidor de depuración',
        data: {'host': input.host, 'port': input.port, 'error': detail},
      );
      return StartDebugHttpFailed(
        CouldNotExecute('debug_http_bind_failed', details: detail),
      );
    } catch (error) {
      _logger.error(
        'debug_http.start_failed',
        'Fallo inesperado al iniciar el servidor de depuración',
        data: {'host': input.host, 'port': input.port, 'error': '$error'},
      );
      return StartDebugHttpFailed(UnexpectedError(error.toString()));
    }
  }

  @override
  Future<void> stop() async {
    final server = _server;
    final clients = _clients.toList(growable: false);
    _clients.clear();
    _server = null;

    for (final client in clients) {
      await client.close();
    }

    if (server != null) {
      await server.close(force: true);
      _logger.info(
        'debug_http.stopped',
        'Servidor de depuración detenido',
        data: {'host': _host, 'port': _port},
      );
    }
  }

  /// Never lets an exception escape: a single bad request must not take the
  /// server (or the app) down, and its future is never left unhandled.
  Future<void> _handleRequest(HttpRequest request) async {
    try {
      await _dispatch(request);
    } catch (error) {
      _logger.error(
        'debug_http.request_failed',
        'Fallo inesperado atendiendo una petición de depuración',
        data: {'path': request.uri.path, 'error': '$error'},
      );
      await _respondInternalError(request.response);
    }
  }

  Future<void> _dispatch(HttpRequest request) async {
    if (request.method != 'GET') {
      request.response.headers.set(HttpHeaders.allowHeader, 'GET');
      await _writeText(
        request.response,
        HttpStatus.methodNotAllowed,
        'Método no permitido',
      );
      return;
    }

    final path = request.uri.path;
    if (path == '/debug') {
      await _servePage(request.response);
      return;
    }
    if (path == '/debug/events') {
      await _serveEvents(request);
      return;
    }
    if (path == '/debug/events.json') {
      await _serveBacklog(request.response);
      return;
    }
    await _writeText(request.response, HttpStatus.notFound, 'No encontrado');
  }

  Future<void> _servePage(HttpResponse response) async {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType(
      'text',
      'html',
      charset: 'utf-8',
    );
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.headers.set('x-content-type-options', 'nosniff');
    response.write(buildDebugPage(maxClients: _maxClients));
    await response.close();
  }

  Future<void> _serveBacklog(HttpResponse response) async {
    final entries = await _readBacklog(response);
    if (entries == null) return;

    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType(
      'application',
      'json',
      charset: 'utf-8',
    );
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.headers.set('x-content-type-options', 'nosniff');
    response.write(jsonEncode([for (final entry in entries) entry.toJson()]));
    await response.close();
  }

  Future<void> _serveEvents(HttpRequest request) async {
    // A dead SSE peer cannot be detected reliably on a write-only response
    // (the OS buffers writes and `HttpResponse.done` does not fire), so the
    // oldest client is evicted instead of rejecting the new one. Otherwise a
    // few stale tabs would lock the console until the app restarts.
    if (_clients.length >= _maxClients) {
      final oldest = _clients.first;
      _logger.warning(
        'debug_http.client_evicted',
        'Cliente SSE más antiguo desalojado: límite de conexiones alcanzado',
        data: {'clients': _clients.length, 'maxClients': _maxClients},
      );
      // Never await the eviction: a half-dead socket could block the new
      // client's handshake. `close()` marks the client closed synchronously.
      _clients.remove(oldest);
      unawaited(oldest.close());
    }

    final response = request.response;
    final entries = await _readBacklog(response);
    if (entries == null) return;

    // Obtaining the stream can throw before anything is committed; the outer
    // handler then answers a clean 500.
    final stream = _repository.watch();

    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType(
      'text',
      'event-stream',
      charset: 'utf-8',
    );
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    response.headers.set(HttpHeaders.connectionHeader, 'keep-alive');
    response.headers.set('x-accel-buffering', 'no');
    response.headers.set('x-content-type-options', 'nosniff');
    // Without this, `HttpResponse.flush()` waits for `close()` and the browser
    // would never see the first SSE chunk.
    response.bufferOutput = false;

    final client = _SseClient(response, onClosed: _removeClient);
    _clients.add(client);
    client.send('retry: 2000\n\n');
    for (final entry in entries) {
      client.send('data: ${jsonEncode(entry.toJson())}\n\n');
    }
    // The backlog was snapshotted before subscribing, so entries emitted in
    // between may be lost (best effort). Sends are chained per client, so live
    // events enqueued after the backlog can never overtake it on the wire.
    client.attach(stream, _heartbeat);
    await client.flush();
  }

  /// Returns the backlog or answers 500 after logging a repository failure.
  Future<List<AppLogEntry>?> _readBacklog(HttpResponse response) async {
    final result = _repository.read(const ReadDebugEventsQuery());
    if (result case Failure<List<AppLogEntry>>(:final error)) {
      _logger.error(
        'debug_http.backlog_failed',
        'No se pudo leer el backlog de depuración',
        data: {'error': error.message},
      );
      await _writeText(
        response,
        HttpStatus.internalServerError,
        'No se pudo leer el backlog',
      );
      return null;
    }
    return result.valueOrNull!;
  }

  Future<void> _respondInternalError(HttpResponse response) async {
    try {
      await _writeText(
        response,
        HttpStatus.internalServerError,
        'Error interno',
      );
    } catch (_) {
      // The response was already committed (SSE); close it instead.
      await _closeQuietly(response);
    }
  }

  Future<void> _writeText(
    HttpResponse response,
    int status,
    String body,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.text;
    response.write(body);
    await response.close();
  }

  void _removeClient(_SseClient client) {
    _clients.remove(client);
  }
}

/// One SSE connection: serialized writes, live subscription and heartbeat.
///
/// Lifecycle: the backlog is enqueued with [send] before [attach] subscribes to
/// the live feed; then the heartbeat timer keeps the socket warm. [close] (from
/// [DebugHttpService.stop]) or [_fail] (peer gone, write error, stream error or
/// done) cancel the timer, drop the subscription and close the response exactly
/// once. Every entry point checks [_closed] so no timer or subscription can
/// outlive a connection that already ended.
final class _SseClient {
  _SseClient(this._response, {required void Function(_SseClient) onClosed})
    : _onClosed = onClosed {
    unawaited(
      _response.done.then<void>((_) => _fail(), onError: (Object _) => _fail()),
    );
  }

  final HttpResponse _response;
  final void Function(_SseClient) _onClosed;

  /// Serializes chunks so concurrent events/timers never interleave bytes.
  Future<void> _chain = Future<void>.value();
  StreamSubscription<AppLogEntry>? _subscription;
  Timer? _heartbeat;
  bool _closed = false;

  void send(String chunk) {
    if (_closed) return;
    _chain = _chain
        .then<void>((_) async {
          _response.write(chunk);
          await _response.flush();
        })
        .catchError((Object _) => _fail());
  }

  Future<void> flush() => _chain;

  void attach(Stream<AppLogEntry> stream, Duration interval) {
    if (_closed) return;
    try {
      _subscription = stream.listen(
        (entry) => send('data: ${jsonEncode(entry.toJson())}\n\n'),
        onError: (Object _) => _fail(),
        onDone: _fail,
      );
    } catch (_) {
      _fail();
      rethrow;
    }
    // The stream may have ended (or the peer may have vanished) while the
    // subscription was being set up: never leave a heartbeat timer behind.
    if (_closed) {
      final subscription = _subscription;
      _subscription = null;
      unawaited(subscription?.cancel());
      return;
    }
    _heartbeat = Timer.periodic(interval, (_) => send(': ping\n\n'));
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _heartbeat?.cancel();
    _heartbeat = null;
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    await _closeQuietly(_response);
    _onClosed(this);
  }

  void _fail() {
    if (_closed) return;
    _closed = true;
    _heartbeat?.cancel();
    _heartbeat = null;
    final subscription = _subscription;
    _subscription = null;
    unawaited(subscription?.cancel().catchError((Object _) {}));
    _onClosed(this);
    unawaited(_closeQuietly(_response));
  }
}

/// Closing a response that the peer already dropped is best effort.
Future<void> _closeQuietly(HttpResponse response) async {
  await response.close().then<void>((_) {}, onError: (Object _) {});
}
