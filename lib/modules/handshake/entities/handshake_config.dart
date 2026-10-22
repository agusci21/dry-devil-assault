import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';

const Object _unset = Object();

/// Immutable configuration of one handshake capture.
final class HandshakeConfig extends Equatable {
  const HandshakeConfig({
    this.interfaceName = '',
    this.target,
    this.passive = true,
    this.stopAfterFirstHandshake = false,
    this.durationMinutes = 0,
    this.band = HandshakeBand.auto,
  });

  final String interfaceName;
  final WifiAccessPoint? target;

  /// Passive listens without associating, disassociating or answering clients.
  final bool passive;

  /// Stops the capture as soon as a complete handshake is parsed.
  final bool stopAfterFirstHandshake;

  /// `0` means no time limit. The cubit enforces it without relying on the
  /// version-specific timeout flag.
  final int durationMinutes;

  /// Only used when [target] is `null`; targeted captures lock the AP channel.
  final HandshakeBand band;

  bool get hasInterface => interfaceName.trim().isNotEmpty;

  bool get hasTarget => target != null;

  HandshakeConfig copyWith({
    String? interfaceName,
    Object? target = _unset,
    bool? passive,
    bool? stopAfterFirstHandshake,
    int? durationMinutes,
    HandshakeBand? band,
  }) {
    return HandshakeConfig(
      interfaceName: interfaceName ?? this.interfaceName,
      target: identical(target, _unset)
          ? this.target
          : target as WifiAccessPoint?,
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
    target,
    passive,
    stopAfterFirstHandshake,
    durationMinutes,
    band,
  ];
}
