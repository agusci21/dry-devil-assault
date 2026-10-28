import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';

/// Capture tools detected on the device.
///
/// [hcx] is `null` when hcxdumptool is missing or its version is not
/// recognized; hcx backends are then unavailable but airmon may still work.
final class HandshakeToolInfo extends Equatable {
  const HandshakeToolInfo({
    this.hcx,
    required this.convertToolVersion,
    required this.airmonAvailable,
    required this.airodumpAvailable,
    required this.availableBackends,
  });

  final HcxToolInfo? hcx;

  /// `null` when `hcxpcapngtool` is not installed; airmon can still capture
  /// a raw `.cap`, but it cannot produce a `.22000` hash file.
  final String? convertToolVersion;
  final bool airmonAvailable;
  final bool airodumpAvailable;

  /// Installed backends, in preference order (hcx first, then airmon).
  final List<HandshakeBackend> availableBackends;

  bool get hasAny => availableBackends.isNotEmpty;

  String get summary => hasAny
      ? availableBackends.map((backend) => backend.label).join(' · ')
      : 'Sin herramientas de captura';

  @override
  List<Object?> get props => [
    hcx,
    convertToolVersion,
    airmonAvailable,
    airodumpAvailable,
    availableBackends,
  ];
}
