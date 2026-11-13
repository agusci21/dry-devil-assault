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

/// Snapshot of what the current device can run.
final class DosCapabilities extends Equatable {
  const DosCapabilities({
    this.isRoot = false,
    this.tools = const {},
    this.interfaces = const [],
    this.monitorInterfaces = const [],
    this.activeSessionId,
  });

  final bool isRoot;
  final Map<DosToolId, DosToolStatus> tools;
  final List<String> interfaces;
  final List<String> monitorInterfaces;
  final String? activeSessionId;

  bool get hasInterface => interfaces.isNotEmpty;

  bool get hasMonitorInterface => monitorInterfaces.isNotEmpty;

  bool get hasActiveSession => activeSessionId != null;

  DosToolStatus? statusFor(DosToolId toolId) => tools[toolId];

  bool isInstalled(DosToolId toolId) => statusFor(toolId)?.installed ?? false;

  DosCapabilities copyWith({
    bool? isRoot,
    Map<DosToolId, DosToolStatus>? tools,
    List<String>? interfaces,
    List<String>? monitorInterfaces,
    String? activeSessionId,
  }) {
    return DosCapabilities(
      isRoot: isRoot ?? this.isRoot,
      tools: tools ?? this.tools,
      interfaces: interfaces ?? this.interfaces,
      monitorInterfaces: monitorInterfaces ?? this.monitorInterfaces,
      activeSessionId: activeSessionId ?? this.activeSessionId,
    );
  }

  @override
  List<Object?> get props => [
    isRoot,
    _toolsKey(tools),
    interfaces.join('|'),
    monitorInterfaces.join('|'),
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
