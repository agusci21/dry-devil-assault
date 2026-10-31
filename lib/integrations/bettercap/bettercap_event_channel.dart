import 'dart:async';
import 'dart:io';

import 'package:dry_devil/integrations/bettercap/i_bettercap_event_channel.dart';

/// Canal WebSocket de eventos de Bettercap.
///
/// - Solo reenvía frames de texto; los binarios se descartan.
/// - Expone un stream broadcast para permitir varios consumidores.
/// - Cualquier error del socket termina el stream con error, sin lanzar la
///   excepción al llamador de [connect].
final class BettercapEventChannel implements IBettercapEventChannel {
  final StreamController<String> _controller =
      StreamController<String>.broadcast();

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  bool _closing = false;
  bool _disposed = false;

  @override
  Stream<String> get frames => _controller.stream;

  @override
  Future<void> connect(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    if (_disposed) return;
    await _teardown();

    final WebSocket socket;
    try {
      socket = await WebSocket.connect(uri.toString(), headers: headers);
    } catch (error, stackTrace) {
      _fail(error, stackTrace);
      await _controller.done;
      return;
    }

    // `close()` pudo ejecutarse mientras se resolvía la conexión.
    if (_disposed) {
      await socket.close();
      return;
    }

    _socket = socket;
    _subscription = socket.listen(
      (dynamic data) {
        if (data is String && !_controller.isClosed) {
          _controller.add(data);
        }
      },
      onError: _fail,
      onDone: _finish,
      cancelOnError: true,
    );
  }

  @override
  Future<void> close() async {
    if (_disposed) return;
    _disposed = true;
    await _teardown();
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  /// Cierra el socket actual sin finalizar el stream (permite reconectar).
  Future<void> _teardown() async {
    _closing = true;
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();

    final socket = _socket;
    _socket = null;
    if (socket != null) {
      await socket.close();
    }
    _closing = false;
  }

  /// Publica el error y termina el stream. Idempotente.
  void _fail(Object error, StackTrace stackTrace) {
    if (!_disposed && !_controller.isClosed) {
      _disposed = true;
      _socket = null;
      _subscription = null;
      _controller.addError(error, stackTrace);
      unawaited(_controller.close());
    }
  }

  /// El peer cerró el socket sin error: termina el stream limpiamente.
  void _finish() {
    if (!_closing && !_disposed && !_controller.isClosed) {
      _disposed = true;
      _socket = null;
      _subscription = null;
      unawaited(_controller.close());
    }
  }
}
