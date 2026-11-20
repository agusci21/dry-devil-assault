// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Resultado de un ping de confianza ejecutado por el engine local.
///
/// [latency] es el RTT medido por el servidor; [device] es la vista actualizada
/// del par (puede traer `last_seen` nuevo). No contiene claves ni firmas.
final class TrustPingReceipt extends Equatable {
  const TrustPingReceipt({
    required this.pingId,
    required this.latency,
    required this.device,
  });

  /// Identificador del ping asignado por el engine.
  final String pingId;

  /// Latencia de ida y vuelta medida por el engine.
  final Duration latency;

  /// Dispositivo actualizado después del ping.
  final TrustedDevice device;

  @override
  List<Object?> get props => [pingId, latency, device];

  @override
  String toString() =>
      'TrustPingReceipt(pingId: $pingId, '
      'latencyMs: ${latency.inMilliseconds}, device: ${device.id})';
}

/// Resultado de un unpair local.
///
/// [peerNotified] indica si el aviso al par se entregó; `false` significa que
/// el dispositivo se eliminó localmente pero el peer no respondió.
final class TrustUnpairReceipt extends Equatable {
  const TrustUnpairReceipt({required this.peerNotified});

  /// `true` si el par confirmó el aviso de desvinculación.
  final bool peerNotified;

  @override
  List<Object?> get props => [peerNotified];

  @override
  String toString() => 'TrustUnpairReceipt(peerNotified: $peerNotified)';
}
