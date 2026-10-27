import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/i_debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/query/read_debug_events_query.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/debug_http_service.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_input.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_output.dart';

import '../../../core/logging/logging_test_helpers.dart';

const Duration _timeout = Duration(seconds: 2);

/// Repository fake: in-memory backlog plus a broadcast live feed.
final class _FakeRepository implements IDebugEventsRepository {
  List<AppLogEntry> backlog = const <AppLogEntry>[];
  Result<List<AppLogEntry>>? readResult;
  Object? readError;
  Stream<AppLogEntry>? watchStream;
  int readCalls = 0;

  final StreamController<AppLogEntry> _controller =
      StreamController<AppLogEntry>.broadcast();

  @override
  Result<List<AppLogEntry>> read(ReadDebugEventsQuery query) {
    readCalls++;
    final error = readError;
    if (error != null) throw error;
    final overrideResult = readResult;
    if (overrideResult != null) return overrideResult;
    return Success<List<AppLogEntry>>(backlog);
  }

  @override
  Stream<AppLogEntry> watch() => watchStream ?? _controller.stream;

  bool get hasListener => _controller.hasListener;

  void emit(AppLogEntry entry) => _controller.add(entry);

  Future<void> dispose() => _controller.close();
}

/// Stream whose subscription blows up synchronously, like a broken feed.
final class _ThrowingStream extends Stream<AppLogEntry> {
  @override
  StreamSubscription<AppLogEntry> listen(
    void Function(AppLogEntry event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    throw StateError('watch failed');
  }
}

/// Stream that reports "done" synchronously while `listen` is still running,
/// so the subscriber marks itself closed before it receives the subscription.
final class _DoneOnListenStream extends Stream<AppLogEntry> {
  final StreamController<AppLogEntry> _controller =
      StreamController<AppLogEntry>();

  @override
  StreamSubscription<AppLogEntry> listen(
    void Function(AppLogEntry event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    onDone?.call();
    return _controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  Future<void> dispose() => _controller.close();
}

AppLogEntry buildEntry(int second) {
  return AppLogEntry(
    timestamp: DateTime.utc(2026, 1, 1, 12, 0, second),
    level: AppLogLevel.info,
    event: 'test.event',
    message: 'entry $second',
  );
}

Uri _uri(int port, String path) => Uri.parse('http://127.0.0.1:$port$path');

Future<HttpClientResponse> _get(
  HttpClient client,
  int port,
  String path,
) async {
  final request = await client.getUrl(_uri(port, path)).timeout(_timeout);
  return request.close().timeout(_timeout);
}

Future<HttpClientResponse> _post(
  HttpClient client,
  int port,
  String path,
) async {
  final request = await client.postUrl(_uri(port, path)).timeout(_timeout);
  return request.close().timeout(_timeout);
}

Future<String> _readBody(HttpClientResponse response) {
  return response.transform(utf8.decoder).join().timeout(_timeout);
}

Future<int> _start(DebugHttpService service) async {
  final output = await service.start(
    const StartDebugHttpInput(host: '127.0.0.1', port: 0),
  );
  expect(output, isA<StartDebugHttpSuccess>());
  final success = output as StartDebugHttpSuccess;
  expect(success.port, greaterThan(0));
  return success.port;
}

Future<HttpClientResponse> _openSse(HttpClient client, int port) async {
  final response = await _get(client, port, '/debug/events');
  expect(response.statusCode, HttpStatus.ok);
  expect(response.headers.contentType?.mimeType, 'text/event-stream');
  expect(response.headers.contentType?.charset, 'utf-8');
  expect(response.headers.value(HttpHeaders.cacheControlHeader), 'no-cache');
  expect(response.headers.value(HttpHeaders.connectionHeader), 'keep-alive');
  expect(response.headers.value('x-accel-buffering'), 'no');
  expect(response.headers.value('x-content-type-options'), 'nosniff');
  return response;
}

/// Accumulates decoded SSE bytes until [condition] holds or the stream ends.
final class _SseReader {
  _SseReader(HttpClientResponse response)
    : _iterator = StreamIterator<List<int>>(response);

  final StreamIterator<List<int>> _iterator;
  final StringBuffer _buffer = StringBuffer();

  Future<String> until(bool Function(String text) condition) async {
    while (!condition(_buffer.toString())) {
      final hasNext = await _iterator.moveNext().timeout(_timeout);
      if (!hasNext) break;
      _buffer.write(utf8.decode(_iterator.current));
    }
    return _buffer.toString();
  }

  /// Returns true when the server closes the stream (no more chunks).
  Future<bool> waitDone() async {
    while (await _iterator.moveNext().timeout(_timeout)) {}
    return true;
  }

  Future<void> cancel() async {
    await _iterator.cancel();
  }
}

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(_timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condición no alcanzada a tiempo');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  late HttpClient client;
  late _FakeRepository repository;
  late RecordingLogger logger;
  late DebugHttpService service;

  setUp(() {
    // Wide enough for the max-clients test (several SSE connections at once).
    client = HttpClient()..maxConnectionsPerHost = 64;
    repository = _FakeRepository();
    logger = RecordingLogger();
    service = DebugHttpService(repository: repository, logger: logger);
  });

  tearDown(() async {
    await service.stop();
    client.close(force: true);
    await repository.dispose();
  });

  group('StartDebugHttpInput', () {
    test('defaults the host and compares by host and port', () {
      const input = StartDebugHttpInput(port: 8080);

      expect(input.host, '0.0.0.0');
      expect(input.port, 8080);
      expect(input, const StartDebugHttpInput(port: 8080));
      expect(input.hashCode, const StartDebugHttpInput(port: 8080).hashCode);
      expect(input.props, <Object?>['0.0.0.0', 8080]);
      expect(
        input,
        isNot(const StartDebugHttpInput(host: '127.0.0.1', port: 8080)),
      );
      expect(input, isNot(const StartDebugHttpInput(port: 8081)));
    });
  });

  group('DebugHttpService.start', () {
    test('binds on port 0 and reuses the running server', () async {
      var binds = 0;
      service = DebugHttpService(
        repository: repository,
        logger: logger,
        binder: (host, port) async {
          binds++;
          return HttpServer.bind(host, port);
        },
      );

      final first = await service.start(
        const StartDebugHttpInput(host: '127.0.0.1', port: 0),
      );
      expect(first, isA<StartDebugHttpSuccess>());
      final success = first as StartDebugHttpSuccess;
      expect(success.host, '127.0.0.1');
      expect(success.port, greaterThan(0));
      expect(success.reused, isFalse);

      final second = await service.start(
        const StartDebugHttpInput(host: '127.0.0.1', port: 1),
      );
      expect(second, isA<StartDebugHttpSuccess>());
      final again = second as StartDebugHttpSuccess;
      expect(again.reused, isTrue);
      expect(again.host, '127.0.0.1');
      expect(again.port, success.port);
      expect(binds, 1);

      final started = logger.events('debug_http.started');
      expect(started, hasLength(1));
      expect(started.single.data, <String, Object?>{
        'host': '127.0.0.1',
        'port': success.port,
      });
    });

    test(
      'maps SocketException to CouldNotExecute and logs the error',
      () async {
        service = DebugHttpService(
          repository: repository,
          logger: logger,
          binder: (host, port) async {
            throw SocketException(
              'bind denied',
              osError: OSError('Permission denied', 13),
            );
          },
        );

        final output = await service.start(
          const StartDebugHttpInput(host: '127.0.0.1', port: 80),
        );

        expect(output, isA<StartDebugHttpFailed>());
        final error = (output as StartDebugHttpFailed).error;
        expect(error, isA<CouldNotExecute>());
        expect(error.code, 'debug_http_bind_failed');
        expect((error as CouldNotExecute).details, 'Permission denied');

        final logged = logger.events('debug_http.start_failed');
        expect(logged, hasLength(1));
        expect(logged.single.level, AppLogLevel.error);
        expect(logged.single.data['error'], 'Permission denied');
      },
    );

    test('maps unexpected bind errors to UnexpectedError', () async {
      service = DebugHttpService(
        repository: repository,
        logger: logger,
        binder: (host, port) async => throw StateError('bind exploded'),
      );

      final output = await service.start(
        const StartDebugHttpInput(host: '127.0.0.1', port: 8080),
      );

      expect(output, isA<StartDebugHttpFailed>());
      final error = (output as StartDebugHttpFailed).error;
      expect(error, isA<UnexpectedError>());
      expect((error as UnexpectedError).details, contains('bind exploded'));
      expect(logger.events('debug_http.start_failed'), hasLength(1));
    });
  });

  group('DebugHttpService routes', () {
    test(
      'GET /debug serves the embedded HTML page with security headers',
      () async {
        final port = await _start(service);

        final response = await _get(client, port, '/debug');
        final body = await _readBody(response);

        expect(response.statusCode, HttpStatus.ok);
        expect(response.headers.contentType?.mimeType, 'text/html');
        expect(response.headers.contentType?.charset, 'utf-8');
        expect(
          response.headers.value(HttpHeaders.cacheControlHeader),
          'no-store',
        );
        expect(response.headers.value('x-content-type-options'), 'nosniff');
        expect(body, startsWith('<!DOCTYPE html>'));
        expect(body, contains("EventSource('/debug/events')"));
      },
    );

    test('GET /debug/events.json returns the backlog as JSON', () async {
      final first = buildEntry(1);
      final second = buildEntry(2);
      repository.backlog = <AppLogEntry>[first, second];
      final port = await _start(service);

      final response = await _get(client, port, '/debug/events.json');
      final body = await _readBody(response);

      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers.contentType?.mimeType, 'application/json');
      expect(response.headers.contentType?.charset, 'utf-8');
      expect(
        response.headers.value(HttpHeaders.cacheControlHeader),
        'no-store',
      );
      expect(response.headers.value('x-content-type-options'), 'nosniff');

      final decoded = jsonDecode(body) as List<dynamic>;
      expect(decoded, hasLength(2));
      expect(decoded.first, first.toJson());
      expect(decoded.last, second.toJson());
      expect(repository.readCalls, 1);
    });

    test('answers 405 for other methods and 404 for unknown paths', () async {
      final port = await _start(service);

      final rejected = await _post(client, port, '/debug');
      expect(rejected.statusCode, HttpStatus.methodNotAllowed);
      expect(rejected.headers.value(HttpHeaders.allowHeader), 'GET');
      expect(await _readBody(rejected), contains('Método no permitido'));

      final missing = await _get(client, port, '/no-existe');
      expect(missing.statusCode, HttpStatus.notFound);
      expect(await _readBody(missing), contains('No encontrado'));
    });
  });

  group('DebugHttpService SSE', () {
    test('streams the retry hint, backlog and live entries', () async {
      final first = buildEntry(1);
      final second = buildEntry(2);
      repository.backlog = <AppLogEntry>[first];
      final port = await _start(service);

      final response = await _openSse(client, port);
      final reader = _SseReader(response);

      final backlogText = await reader.until(
        (text) =>
            text.contains('retry: 2000') &&
            text.contains(jsonEncode(first.toJson())),
      );
      expect(backlogText, contains('retry: 2000\n\n'));
      expect(backlogText, contains('data: ${jsonEncode(first.toJson())}\n\n'));

      await _waitFor(() => repository.hasListener);
      repository.emit(second);
      final liveText = await reader.until(
        (text) => text.contains(jsonEncode(second.toJson())),
      );
      expect(liveText, contains('data: ${jsonEncode(second.toJson())}\n\n'));

      await reader.cancel();
    });

    test('sends heartbeat pings', () async {
      service = DebugHttpService(
        repository: repository,
        logger: logger,
        heartbeat: const Duration(milliseconds: 30),
      );
      final port = await _start(service);

      final response = await _openSse(client, port);
      final reader = _SseReader(response);

      final text = await reader.until((value) => value.contains(': ping'));
      expect(text, contains(': ping\n\n'));

      await service.stop();
      expect(logger.events('debug_http.stopped'), hasLength(1));
    });

    test('evicts the oldest client when the limit is reached', () async {
      service = DebugHttpService(
        repository: repository,
        logger: logger,
        maxClients: 1,
      );
      final port = await _start(service);

      final firstClient = HttpClient();
      final firstReader = _SseReader(await _openSse(firstClient, port));
      await firstReader.until((text) => text.contains('retry: 2000'));

      // A dead SSE peer cannot be detected on a write-only response, so the
      // oldest connection is closed to make room for the new one.
      final secondReader = _SseReader(await _openSse(client, port));
      final secondText = await secondReader.until(
        (value) => value.contains('retry: 2000'),
      );
      expect(secondText, contains('retry: 2000'));

      final evictions = logger.events('debug_http.client_evicted');
      expect(evictions, hasLength(1));
      expect(evictions.single.level, AppLogLevel.warning);
      expect(await firstReader.waitDone(), isTrue);

      final thirdReader = _SseReader(await _openSse(client, port));
      await thirdReader.until((value) => value.contains('retry: 2000'));
      expect(logger.events('debug_http.client_evicted'), hasLength(2));
      await secondReader.cancel();
      await thirdReader.cancel();

      firstClient.close(force: true);
    });

    test('a live stream error ends only the SSE connection', () async {
      final feed = StreamController<AppLogEntry>();
      repository.watchStream = feed.stream;
      final port = await _start(service);

      final response = await _openSse(client, port);
      final reader = _SseReader(response);
      final text = await reader.until((value) => value.contains('retry: 2000'));
      expect(text, contains('retry: 2000\n\n'));

      feed.addError(StateError('boom'));

      expect(await reader.waitDone(), isTrue);

      final page = await _get(client, port, '/debug');
      expect(page.statusCode, HttpStatus.ok);
      expect(await _readBody(page), contains('<!DOCTYPE html>'));

      await feed.close();
    });

    test(
      'a stream that reports done on listen closes the connection',
      () async {
        final feed = _DoneOnListenStream();
        repository.watchStream = feed;
        final port = await _start(service);

        // `_openSse` already validates 200 and the SSE headers. The retry
        // chunk is not observable here: the synchronous `done` closes the
        // response before the queued first chunk is flushed.
        final response = await _openSse(client, port);
        final reader = _SseReader(response);

        expect(await reader.waitDone(), isTrue);

        final page = await _get(client, port, '/debug');
        expect(page.statusCode, HttpStatus.ok);
        expect(await _readBody(page), contains('<!DOCTYPE html>'));

        await feed.dispose();
      },
    );

    test('a disconnected client does not break the server', () async {
      final port = await _start(service);

      final sseClient = HttpClient();
      final reader = _SseReader(await _openSse(sseClient, port));
      await reader.until((text) => text.contains('retry: 2000'));

      sseClient.close(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final page = await _get(client, port, '/debug');
      expect(page.statusCode, HttpStatus.ok);
      expect(await _readBody(page), contains('<!DOCTYPE html>'));
    });
  });

  group('DebugHttpService failures', () {
    test('a repository Failure answers 500 on both backlog routes', () async {
      repository.readResult = const Failure<List<AppLogEntry>>(
        CouldNotExecute('backlog_unavailable'),
      );
      final port = await _start(service);

      final events = await _get(client, port, '/debug/events');
      expect(events.statusCode, HttpStatus.internalServerError);
      expect(await _readBody(events), contains('No se pudo leer el backlog'));

      final json = await _get(client, port, '/debug/events.json');
      expect(json.statusCode, HttpStatus.internalServerError);
      expect(await _readBody(json), contains('No se pudo leer el backlog'));

      final logged = logger.events('debug_http.backlog_failed');
      expect(logged, hasLength(2));
      expect(logged.first.level, AppLogLevel.error);
    });

    test('a throwing read answers a controlled 500', () async {
      repository.readError = StateError('read boom');
      final port = await _start(service);

      final response = await _get(client, port, '/debug/events.json');

      expect(response.statusCode, HttpStatus.internalServerError);
      expect(await _readBody(response), contains('Error interno'));
      final logged = logger.events('debug_http.request_failed');
      expect(logged, hasLength(1));
      expect(logged.single.data['error'], contains('read boom'));
    });

    test(
      'a throwing live stream is contained and the server keeps serving',
      () async {
        repository.watchStream = _ThrowingStream();
        final port = await _start(service);

        final response = await _get(client, port, '/debug/events');
        await _readBody(response);
        expect(logger.events('debug_http.request_failed'), hasLength(1));

        final page = await _get(client, port, '/debug');
        expect(page.statusCode, HttpStatus.ok);
        await _readBody(page);
      },
    );
  });

  group('DebugHttpService.stop', () {
    test('closes the port, is idempotent and can start again', () async {
      final port = await _start(service);

      await service.stop();
      expect(logger.events('debug_http.stopped'), hasLength(1));

      await service.stop();
      expect(logger.events('debug_http.stopped'), hasLength(1));

      await expectLater(
        client
            .getUrl(_uri(port, '/debug'))
            .then((request) => request.close())
            .timeout(_timeout),
        throwsA(isA<SocketException>()),
      );

      final restarted = await service.start(
        const StartDebugHttpInput(host: '127.0.0.1', port: 0),
      );
      expect(restarted, isA<StartDebugHttpSuccess>());
      expect((restarted as StartDebugHttpSuccess).port, greaterThan(0));
    });
  });
}
