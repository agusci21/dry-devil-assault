// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:collection';

import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Bus de eventos de confianza en memoria.
///
/// Guarda los últimos [maxEvents] eventos en un ring, asigna IDs incrementales
/// y los emite por un stream broadcast. Sin Flutter, sin I/O y sin
/// persistencia: el estado durable vive en el repositorio de dispositivos.
final class TrustEventBus {
  TrustEventBus({int maxEvents = 200, DateTime Function()? now})
    : _maxEvents = maxEvents,
      _now = now ?? DateTime.now {
    if (maxEvents < 1) {
      throw ArgumentError.value(maxEvents, 'maxEvents', 'debe ser >= 1');
    }
  }

  final int _maxEvents;
  final DateTime Function() _now;
  final StreamController<TrustEvent> _controller =
      StreamController<TrustEvent>.broadcast();
  final ListQueue<TrustEvent> _events = ListQueue<TrustEvent>();

  int _lastId = 0;
  bool _disposed = false;

  /// Eventos emitidos en orden, para suscriptores nuevos y en vivo.
  Stream<TrustEvent> get stream => _controller.stream;

  /// Crea, retiene y emite un evento.
  ///
  /// Lanza [StateError] si el bus ya fue cerrado: publicar después de
  /// [dispose] es un error de programación, no un fallo de dominio.
  TrustEvent publish({
    required TrustEventKind kind,
    required String deviceId,
    required String deviceName,
    required PairingTransport transport,
    required String message,
  }) {
    if (_disposed) {
      throw StateError('TrustEventBus ya fue cerrado');
    }
    final event = TrustEvent(
      id: ++_lastId,
      kind: kind,
      deviceId: deviceId,
      deviceName: deviceName,
      transport: transport,
      message: message,
      at: _now().toUtc(),
    );
    if (_events.length >= _maxEvents) {
      _events.removeFirst();
    }
    _events.add(event);
    _controller.add(event);
    return event;
  }

  /// Eventos retenidos con `id > [id]`; si [id] es `null`, todos los retenidos.
  List<TrustEvent> since(int? id) {
    final matching = id == null
        ? _events.toList(growable: false)
        : [
            for (final event in _events)
              if (event.id > id) event,
          ];
    return List<TrustEvent>.unmodifiable(matching);
  }

  /// Cierra el stream. Es idempotente.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_controller.close());
  }
}
