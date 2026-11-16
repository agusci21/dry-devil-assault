import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/entities/router_optional_software.dart';

/// Native tools required by the auditing modules.
enum SoftwareToolId {
  nmap,
  hashcat,
  hcxdumptool,
  hcxpcapngtool,
  iw,
  bettercap,
  hping3,
  nping,
  siege,
  slowhttptest,
  yersinia,
  arping,
  macof,
}

extension SoftwareToolInfo on SoftwareToolId {
  String get label => switch (this) {
    SoftwareToolId.nmap => 'Nmap',
    SoftwareToolId.hashcat => 'Hashcat',
    SoftwareToolId.hcxdumptool => 'hcxdumptool',
    SoftwareToolId.hcxpcapngtool => 'hcxpcapngtool (hcxtools)',
    SoftwareToolId.iw => 'iw',
    SoftwareToolId.bettercap => 'Bettercap',
    SoftwareToolId.hping3 => 'hping3',
    SoftwareToolId.nping => 'Nping',
    SoftwareToolId.siege => 'Siege',
    SoftwareToolId.slowhttptest => 'Slowhttptest',
    SoftwareToolId.yersinia => 'yersinia',
    SoftwareToolId.arping => 'arping',
    SoftwareToolId.macof => 'macof',
  };

  String get executable => switch (this) {
    SoftwareToolId.nmap => 'nmap',
    SoftwareToolId.hashcat => 'hashcat',
    SoftwareToolId.hcxdumptool => 'hcxdumptool',
    SoftwareToolId.hcxpcapngtool => 'hcxpcapngtool',
    SoftwareToolId.iw => 'iw',
    SoftwareToolId.bettercap => 'bettercap',
    SoftwareToolId.hping3 => 'hping3',
    SoftwareToolId.nping => 'nping',
    SoftwareToolId.siege => 'siege',
    SoftwareToolId.slowhttptest => 'slowhttptest',
    SoftwareToolId.yersinia => 'yersinia',
    SoftwareToolId.arping => 'arping',
    SoftwareToolId.macof => 'macof',
  };

  List<String> get versionArguments => switch (this) {
    SoftwareToolId.hcxdumptool || SoftwareToolId.hcxpcapngtool => const ['-v'],
    SoftwareToolId.bettercap => const ['-version'],
    SoftwareToolId.slowhttptest => const ['-h'],
    SoftwareToolId.yersinia || SoftwareToolId.arping => const ['-V'],
    SoftwareToolId.macof => const ['-h'],
    _ => const ['--version'],
  };

  /// Optional tools never block startup: if they are missing, the modules that
  /// use them (Handshake, DoS resources) degrade and disable their techniques.
  bool get isOptional =>
      this == SoftwareToolId.hcxdumptool ||
      this == SoftwareToolId.hcxpcapngtool ||
      this == SoftwareToolId.yersinia ||
      this == SoftwareToolId.arping ||
      this == SoftwareToolId.macof;

  /// Debian/Raspberry Pi OS package that provides the tool.
  String get packageName => switch (this) {
    SoftwareToolId.hcxpcapngtool => 'hcxtools',
    SoftwareToolId.nping => 'nmap',
    SoftwareToolId.arping => 'iputils-arping',
    SoftwareToolId.macof => 'dsniff',
    _ => executable,
  };
}

/// Result of probing one native tool.
final class SoftwareTool extends Equatable {
  const SoftwareTool({required this.id, required this.installed, this.version});

  const SoftwareTool.missing(this.id) : installed = false, version = null;

  final SoftwareToolId id;
  final bool installed;

  /// First line reported by the tool, or `null` when it could not be read.
  final String? version;

  bool get isMissing => !installed;

  @override
  List<Object?> get props => [id, installed, version];
}

/// Snapshot of every required tool and the install operation derived from it.
final class SoftwareReport extends Equatable {
  const SoftwareReport(
    this.tools, {
    this.optionalRouterTools = const [],
    this.auditTools = const [],
  });

  final List<SoftwareTool> tools;

  /// Router Audit tools that are optional for the app to start.
  final List<RouterOptionalSoftware> optionalRouterTools;

  /// Herramientas de auditoría descargables desde el Home.
  final List<AuditToolStatus> auditTools;

  SoftwareReport copyWith({
    List<SoftwareTool>? tools,
    List<RouterOptionalSoftware>? optionalRouterTools,
    List<AuditToolStatus>? auditTools,
  }) {
    return SoftwareReport(
      tools ?? this.tools,
      optionalRouterTools: optionalRouterTools ?? this.optionalRouterTools,
      auditTools: auditTools ?? this.auditTools,
    );
  }

  bool get allInstalled => tools
      .where((tool) => !tool.id.isOptional)
      .every((tool) => tool.installed);

  List<SoftwareTool> get missing => [
    for (final tool in tools)
      if (tool.isMissing && !tool.id.isOptional) tool,
  ];

  List<SoftwareTool> get optionalMissing => [
    for (final tool in tools)
      if (tool.isMissing && tool.id.isOptional) tool,
  ];

  /// Herramientas de auditoría descargables que todavía faltan.
  List<AuditToolStatus> get missingAuditTools => [
    for (final tool in auditTools)
      if (tool.isMissing) tool,
  ];

  bool get auditToolsInstalled =>
      auditTools.isNotEmpty && missingAuditTools.isEmpty;

  /// Unique package names required to install everything that is missing.
  List<String> get missingPackages {
    final packages = <String>{for (final tool in missing) tool.id.packageName};
    final sorted = packages.toList()..sort();
    return sorted;
  }

  SoftwareTool? tool(SoftwareToolId id) {
    for (final tool in tools) {
      if (tool.id == id) return tool;
    }
    return null;
  }

  /// hcxdumptool and hcxpcapngtool must be built from matching versions.
  bool get hcxtoolsVersionsMatch {
    final dump = tool(SoftwareToolId.hcxdumptool)?.version;
    final convert = tool(SoftwareToolId.hcxpcapngtool)?.version;
    if (dump == null || convert == null) return true;
    final a = _versionCore(dump);
    final b = _versionCore(convert);
    if (a == null || b == null) return true;
    return a == b;
  }

  static String? _versionCore(String value) {
    final match = RegExp(r'\d+(?:\.\d+){0,2}').firstMatch(value);
    return match?.group(0);
  }

  @override
  List<Object?> get props => [tools, optionalRouterTools, auditTools];
}
