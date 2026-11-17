import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

/// Installation/version state of one external tool.
final class DosToolStatus extends Equatable {
  const DosToolStatus({
    required this.toolId,
    required this.installed,
    this.version,
  });

  final DosToolId toolId;
  final bool installed;
  final String? version;

  @override
  List<Object?> get props => [toolId, installed, version];
}

/// Operational type of a wireless interface as reported by `iw`.
enum DosWirelessInterfaceType { managed, monitor, other }

/// One wireless interface detected through `iw dev`.
///
/// [phy], [channel] and [frequencyMhz] are best-effort: they are filled when
/// the `iw` output is simple enough to parse and left `null` otherwise.
final class DosWirelessInterface extends Equatable {
  const DosWirelessInterface({
    required this.name,
    required this.type,
    this.phy,
    this.channel,
    this.frequencyMhz,
  });

  final String name;
  final DosWirelessInterfaceType type;
  final String? phy;
  final int? channel;
  final int? frequencyMhz;

  /// Managed interfaces can be switched to monitor mode by the monitor manager.
  bool get isMonitorable => type == DosWirelessInterfaceType.managed;

  bool get isMonitor => type == DosWirelessInterfaceType.monitor;

  @override
  List<Object?> get props => [name, type, phy, channel, frequencyMhz];
}

/// Snapshot of what the current device can run.
final class DosCapabilities extends Equatable {
  const DosCapabilities({
    this.isRoot = false,
    this.tools = const {},
    this.interfaces = const [],
    this.monitorInterfaces = const [],
    this.wirelessInterfaces = const [],
    this.iwAvailable = true,
    this.activeSessionId,
  });

  final bool isRoot;
  final Map<DosToolId, DosToolStatus> tools;
  final List<String> interfaces;

  /// Interfaces already running in monitor mode.
  final List<String> monitorInterfaces;

  /// Wireless interfaces reported by `iw dev`, with their type and phy.
  final List<DosWirelessInterface> wirelessInterfaces;

  /// Whether `iw` could be executed during the probe. When it could not, the
  /// availability reason tells the operator to install/provide `iw`.
  final bool iwAvailable;

  final String? activeSessionId;

  bool get hasInterface => interfaces.isNotEmpty;

  bool get hasMonitorInterface => monitorInterfaces.isNotEmpty;

  /// Managed wireless interfaces that can be switched to monitor mode.
  List<String> get monitorableInterfaces => [
    for (final iface in wirelessInterfaces)
      if (iface.isMonitorable) iface.name,
  ];

  bool get hasMonitorableInterface => monitorableInterfaces.isNotEmpty;

  /// True when a wireless run can start: either an existing monitor interface
  /// or a managed one the monitor manager can switch.
  bool get hasWirelessInterface =>
      hasMonitorInterface ||
      hasMonitorableInterface ||
      wirelessInterfaces.any((iface) => iface.isMonitor);

  /// Interfaces valid for a wireless run: managed ones the monitor manager can
  /// switch, followed by interfaces already in monitor mode.
  List<String> get wirelessInterfaceOptions {
    final names = <String>[];
    for (final name in monitorableInterfaces) {
      if (!names.contains(name)) names.add(name);
    }
    for (final name in monitorInterfaces) {
      if (!names.contains(name)) names.add(name);
    }
    return names;
  }

  /// Actionable reason why no wireless run can start, or `null` when one can.
  String? get wirelessUnavailableReason {
    if (hasWirelessInterface) return null;
    if (!isRoot) {
      return 'Requiere root: iniciá Dry Devil con privilegios de root.';
    }
    if (!iwAvailable) {
      return 'Falta iw (paquete iw). Instalalo para detectar la interfaz WiFi.';
    }
    return 'No hay interfaz WiFi gestionada ni en modo monitor. '
        'Verificá el adaptador con iw dev.';
  }

  bool get hasActiveSession => activeSessionId != null;

  DosToolStatus? statusFor(DosToolId toolId) => tools[toolId];

  bool isInstalled(DosToolId toolId) => statusFor(toolId)?.installed ?? false;

  DosCapabilities copyWith({
    bool? isRoot,
    Map<DosToolId, DosToolStatus>? tools,
    List<String>? interfaces,
    List<String>? monitorInterfaces,
    List<DosWirelessInterface>? wirelessInterfaces,
    bool? iwAvailable,
    String? activeSessionId,
  }) {
    return DosCapabilities(
      isRoot: isRoot ?? this.isRoot,
      tools: tools ?? this.tools,
      interfaces: interfaces ?? this.interfaces,
      monitorInterfaces: monitorInterfaces ?? this.monitorInterfaces,
      wirelessInterfaces: wirelessInterfaces ?? this.wirelessInterfaces,
      iwAvailable: iwAvailable ?? this.iwAvailable,
      activeSessionId: activeSessionId ?? this.activeSessionId,
    );
  }

  @override
  List<Object?> get props => [
    isRoot,
    _toolsKey(tools),
    interfaces.join('|'),
    monitorInterfaces.join('|'),
    _wirelessKey(wirelessInterfaces),
    iwAvailable,
    activeSessionId,
  ];
}

/// Result of checking whether a technique can run right now.
final class DosTechniqueAvailability extends Equatable {
  const DosTechniqueAvailability._({required this.available, this.reason});

  const DosTechniqueAvailability.available() : this._(available: true);

  const DosTechniqueAvailability.unavailable(String reason)
    : this._(available: false, reason: reason);

  final bool available;

  /// Legible reason when [available] is false.
  final String? reason;

  @override
  List<Object?> get props => [available, reason];
}

String _wirelessKey(List<DosWirelessInterface> interfaces) {
  return interfaces
      .map(
        (iface) =>
            '${iface.name}:${iface.type.name}:${iface.phy}:'
            '${iface.channel}:${iface.frequencyMhz}',
      )
      .join('|');
}

String _toolsKey(Map<DosToolId, DosToolStatus> tools) {
  final entries = tools.entries.toList()
    ..sort((a, b) => a.key.name.compareTo(b.key.name));
  return entries
      .map(
        (entry) =>
            '${entry.key.name}:${entry.value.installed}:${entry.value.version}',
      )
      .join('|');
}
