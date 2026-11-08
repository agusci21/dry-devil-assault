import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';

const Object _unset = Object();

/// Immutable configuration of one handshake capture.
final class HandshakeConfig extends Equatable {
  const HandshakeConfig({
    this.interfaceName = '',
    this.targets = const [],
    this.passive = true,
    this.stopAfterFirstHandshake = false,
    this.durationMinutes = 0,
    this.band = HandshakeBand.auto,
  });

  final String interfaceName;

  /// Selected access points. An empty list means a global capture.
  final List<WifiAccessPoint> targets;

  /// Passive listens without associating, disassociating or answering clients.
  final bool passive;

  /// Stops when every selected target has a usable handshake.
  ///
  /// A global capture ([targets] empty) never auto-stops: there is no target
  /// to attribute the hash to. With several targets it waits for all of them.
  final bool stopAfterFirstHandshake;

  /// `0` means no time limit. The cubit enforces it without relying on the
  /// version-specific timeout flag.
  final int durationMinutes;

  /// Only used when there is no single target; targeted captures lock the AP
  /// channel.
  final HandshakeBand band;

  bool get hasInterface => interfaceName.trim().isNotEmpty;

  /// Legacy single-target view used by backends that only support one AP.
  WifiAccessPoint? get target => targets.length == 1 ? targets.first : null;

  bool get hasTarget => targets.isNotEmpty;

  HandshakeConfig copyWith({
    String? interfaceName,
    Object? target = _unset,
    List<WifiAccessPoint>? targets,
    bool? passive,
    bool? stopAfterFirstHandshake,
    int? durationMinutes,
    HandshakeBand? band,
  }) {
    final List<WifiAccessPoint> nextTargets;
    if (targets != null) {
      nextTargets = targets;
    } else if (identical(target, _unset)) {
      nextTargets = this.targets;
    } else if (target == null) {
      nextTargets = const [];
    } else {
      nextTargets = <WifiAccessPoint>[target as WifiAccessPoint];
    }
    return HandshakeConfig(
      interfaceName: interfaceName ?? this.interfaceName,
      targets: nextTargets,
      passive: passive ?? this.passive,
      stopAfterFirstHandshake:
          stopAfterFirstHandshake ?? this.stopAfterFirstHandshake,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      band: band ?? this.band,
    );
  }

  @override
  List<Object?> get props => [
    interfaceName,
    ...targets,
    passive,
    stopAfterFirstHandshake,
    durationMinutes,
    band,
  ];
}
