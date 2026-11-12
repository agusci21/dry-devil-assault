import 'package:equatable/equatable.dart';

/// Result of restoring a WLAN interface to managed mode.
final class InterfaceRestoreResult extends Equatable {
  const InterfaceRestoreResult({required this.wasMonitor});

  final bool wasMonitor;

  @override
  List<Object?> get props => [wasMonitor];
}

/// Current mode of a WLAN interface.
enum WirelessInterfaceMode { managed, monitor, unknown }

extension WirelessInterfaceModeLabel on WirelessInterfaceMode {
  String get label => switch (this) {
    WirelessInterfaceMode.managed => 'gestionado',
    WirelessInterfaceMode.monitor => 'monitor',
    WirelessInterfaceMode.unknown => 'desconocido',
  };
}

/// A physical WLAN interface discovered through `iw`.
final class WirelessInterface extends Equatable {
  const WirelessInterface({
    required this.name,
    this.phy,
    this.type = 'unknown',
    this.channel,
    this.frequencyMhz,
    this.monitorSupported = false,
    this.bands = const {},
  });

  final String name;
  final int? phy;
  final String type;
  final int? channel;
  final int? frequencyMhz;
  final bool monitorSupported;

  /// Bands advertised by this interface's phy, using `iw` numbering:
  /// `1` = 2.4 GHz and `2` = 5 GHz. Empty when undetected.
  final Set<int> bands;

  bool get isMonitor => type.toLowerCase() == 'monitor';

  WirelessInterfaceMode get mode => switch (type.toLowerCase()) {
    'monitor' => WirelessInterfaceMode.monitor,
    'managed' => WirelessInterfaceMode.managed,
    _ => WirelessInterfaceMode.unknown,
  };

  /// Compact one-line description for touch buttons.
  String get summary {
    final parts = <String>[
      type,
      if (channel != null) 'canal $channel',
      if (monitorSupported) 'monitor',
    ];
    return parts.join(' · ');
  }

  @override
  List<Object?> get props => [
    name,
    phy,
    type,
    channel,
    frequencyMhz,
    monitorSupported,
    bands,
  ];
}
