// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';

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
  });

  final String pingId;
  final TrustPongPayload pong;

  /// Tiempo transcurrido entre el envío y el `pong`.
  final Duration latency;

  /// Dispositivo local que respondió, con su último estado conocido.
  final TrustedDevice device;

  @override
  List<Object?> get props => [pingId, pong, latency, device];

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
