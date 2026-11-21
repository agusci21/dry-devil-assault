// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';

/// Último endpoint usado por un `ping`, con su diagnóstico.
///
/// No contiene secretos: solo transporte, host, puerto/MAC y el código estable
/// del error (o `null` si respondió). Alimenta el banner y el detalle del fallo
/// sin exponer excepciones de red crudas.
final class TrustPingAttempt extends Equatable {
  const TrustPingAttempt({
    required this.transport,
    required this.host,
    this.port,
    this.errorCode,
  });

  /// Canal RFCOMM del transporte de confianza (el 1 es de `btshell`).
  static const int bluetoothChannel = 2;

  final PairingTransport transport;
  final String host;

  /// Puerto TCP para HTTP; `null` para Bluetooth.
  final int? port;

  /// Código estable del fallo; `null` cuando el endpoint respondió.
  final String? errorCode;

  bool get succeeded => errorCode == null;

  /// Texto humano para el banner; nunca incluye detalles de socket.
  String describe() => switch (transport) {
    PairingTransport.http =>
      'HTTP $host:${port ?? '—'} ${succeeded ? 'respondió' : 'sin respuesta'}',
    PairingTransport.bt =>
      'BT $host canal $bluetoothChannel '
          '${succeeded ? 'respondió' : 'sin respuesta'}',
  };

  @override
  List<Object?> get props => [transport, host, port, errorCode];

  @override
  String toString() =>
      'TrustPingAttempt(transport: ${transport.wireName}, host: $host, '
      'port: ${port ?? '-'}, error: ${errorCode ?? 'ok'})';
}

/// Resultado exitoso de un `ping` a un dispositivo de confianza.
///
/// No contiene material secreto: [pong] solo lleva la identidad pública y el
/// nonce del par, y [device] es la libreta local.
final class TrustPingResult extends Equatable {
  const TrustPingResult({
    required this.pingId,
    required this.pong,
    required this.latency,
    required this.device,
    this.lastAttempt,
  });

  final String pingId;
  final TrustPongPayload pong;

  /// Tiempo transcurrido entre el envío y el `pong`.
  final Duration latency;

  /// Dispositivo local que respondió, con su último estado conocido.
  final TrustedDevice device;

  /// Endpoint que respondió; `null` en construcciones antiguas.
  final TrustPingAttempt? lastAttempt;

  @override
  List<Object?> get props => [pingId, pong, latency, device, lastAttempt];

  @override
  String toString() =>
      'TrustPingResult(pingId: $pingId, device: ${device.deviceId}, '
      'latency: ${latency.inMilliseconds}ms)';
}

/// Resultado exitoso de revocar la confianza de un dispositivo.
///
/// [peerNotified] indica si el par acusó recibo del sobre de `unpair`; el
/// registro local se borra aunque la notificación falle.
final class TrustUnpairResult extends Equatable {
  const TrustUnpairResult({required this.deviceId, required this.peerNotified});

  final String deviceId;
  final bool peerNotified;

  @override
  List<Object?> get props => [deviceId, peerNotified];

  @override
  String toString() =>
      'TrustUnpairResult(deviceId: $deviceId, peerNotified: $peerNotified)';
}
