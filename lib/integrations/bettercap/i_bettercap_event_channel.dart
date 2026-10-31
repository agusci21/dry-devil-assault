import 'dart:async';

/// Canal de eventos WebSocket de Bettercap (`/api/events`).
///
/// Entrega únicamente frames de texto (JSON). Los frames binarios se ignoran.
abstract interface class IBettercapEventChannel {
  /// Stream broadcast con los frames de texto recibidos.
  Stream<String> get frames;

  /// Abre el WebSocket con las cabeceras indicadas (incluida `Authorization`).
  ///
  /// Los fallos de conexión no se lanzan al llamador: se publican en [frames]
  /// y el stream termina.
  Future<void> connect(Uri uri, {Map<String, String> headers = const {}});

  /// Cierra el socket y el stream de frames. Es idempotente.
  Future<void> close();
}
