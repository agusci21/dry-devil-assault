import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/bettercap/bettercap_event_channel.dart';

/// Levanta un `HttpServer` efímero en loopback y lo cierra en el teardown.
Future<HttpServer> _bind(
  Future<void> Function(HttpRequest request) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    await handler(request);
  });
  return server;
}

Uri _eventsUri(HttpServer server) =>
    Uri.parse('ws://127.0.0.1:${server.port}/api/events');

void main() {
  group('BettercapEventChannel', () {
    test('envía Authorization y solo reenvía frames de texto', () async {
      String? authorization;
      final upgraded = Completer<WebSocket>();
      final server = await _bind((request) async {
        authorization = request.headers.value(HttpHeaders.authorizationHeader);
        final socket = await WebSocketTransformer.upgrade(request);
        upgraded.complete(socket);
        socket.add('frame-1');
        socket.add(<int>[0, 1, 2]);
        socket.add('frame-2');
      });
      final channel = BettercapEventChannel();
      addTearDown(channel.close);

      final received = <String>[];
      final gotSecond = Completer<void>();
      final subscription = channel.frames.listen((frame) {
        received.add(frame);
        if (frame == 'frame-2' && !gotSecond.isCompleted) {
          gotSecond.complete();
        }
      });
      addTearDown(subscription.cancel);

      await channel.connect(
        _eventsUri(server),
        headers: const {'Authorization': 'Basic abc'},
      );
      await gotSecond.future.timeout(const Duration(seconds: 2));
      // Margen para descartar cualquier frame binario rezagado.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(authorization, 'Basic abc');
      expect(received, ['frame-1', 'frame-2']);
      expect(upgraded.isCompleted, isTrue);
    });

    test('close cierra el socket y termina el stream', () async {
      final upgraded = Completer<WebSocket>();
      final server = await _bind((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen(null);
        upgraded.complete(socket);
      });
      final channel = BettercapEventChannel();
      addTearDown(channel.close);
      final done = Completer<void>();
      final subscription = channel.frames.listen(
        null,
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );
      addTearDown(subscription.cancel);

      await channel.connect(_eventsUri(server));
      await upgraded.future.timeout(const Duration(seconds: 2));
      await channel.close();
      await done.future.timeout(const Duration(seconds: 2));

      // Idempotente, y conectar después de cerrar no hace nada.
      await channel.close();
      await channel.connect(_eventsUri(server));
    });

    test('un error de conexión no lanza y termina el stream', () async {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close();
      final channel = BettercapEventChannel();

      final errors = <Object>[];
      final done = Completer<void>();
      final subscription = channel.frames.listen(
        (_) {},
        onError: errors.add,
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );
      addTearDown(subscription.cancel);
      addTearDown(channel.close);

      await channel.connect(Uri.parse('ws://127.0.0.1:$port/api/events'));
      await done.future.timeout(const Duration(seconds: 2));

      expect(errors, isNotEmpty);
      await channel.close();
    });

    test('el cierre del servidor termina el stream sin error', () async {
      final server = await _bind((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        await socket.close();
      });
      final channel = BettercapEventChannel();

      final errors = <Object>[];
      final done = Completer<void>();
      final subscription = channel.frames.listen(
        (_) {},
        onError: errors.add,
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );
      addTearDown(subscription.cancel);
      addTearDown(channel.close);

      await channel.connect(_eventsUri(server));
      await done.future.timeout(const Duration(seconds: 2));

      expect(errors, isEmpty);
      await channel.close();
    });

    test('cerrar durante el handshake cierra el socket al completar', () async {
      final upgraded = Completer<WebSocket>();
      final server = await _bind((request) async {
        // Retrasa el upgrade para forzar la carrera con close().
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen(null);
        upgraded.complete(socket);
        await socket.done;
      });
      final channel = BettercapEventChannel();
      addTearDown(channel.close);

      final connecting = channel.connect(_eventsUri(server));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await channel.close();
      await connecting.timeout(const Duration(seconds: 2));

      await upgraded.future.timeout(const Duration(seconds: 2));
      await channel.close();
    });
  });
}
