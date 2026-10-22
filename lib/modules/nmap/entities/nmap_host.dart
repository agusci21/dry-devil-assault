import 'package:equatable/equatable.dart';

/// Reachability of a scanned host.
enum NmapHostStatus { up, down, unknown }

/// One address reported by nmap (`ipv4`, `ipv6` or `mac`).
final class NmapAddress extends Equatable {
  const NmapAddress({required this.address, required this.type, this.vendor});

  final String address;
  final String type;
  final String? vendor;

  @override
  List<Object?> get props => [address, type, vendor];
}

/// One NSE script result, either host-level or attached to a port.
final class NmapScript extends Equatable {
  const NmapScript({required this.id, required this.output});

  final String id;
  final String output;

  @override
  List<Object?> get props => [id, output];
}

/// One port entry from the nmap XML report.
final class NmapPort extends Equatable {
  const NmapPort({
    required this.port,
    required this.protocol,
    required this.state,
    required this.service,
    this.reason,
    this.product,
    this.version,
    this.extraInfo,
    this.osType,
    this.deviceType,
    this.tunnel,
    this.cpes = const [],
    this.scripts = const [],
  });

  final int port;
  final String protocol;
  final String state;
  final String service;
  final String? reason;
  final String? product;
  final String? version;
  final String? extraInfo;
  final String? osType;
  final String? deviceType;
  final String? tunnel;
  final List<String> cpes;
  final List<NmapScript> scripts;

  bool get isOpen => state == 'open';

  /// `port/protocol`, e.g. `22/tcp`.
  String get label => '$port/$protocol';

  /// Best-effort human description: service, product and version.
  String get serviceLabel {
    final parts = <String>[
      if (service.trim().isNotEmpty) service.trim(),
      if (product?.trim().isNotEmpty ?? false) product!.trim(),
      if (version?.trim().isNotEmpty ?? false) version!.trim(),
    ];
    if (parts.isEmpty) return 'servicio desconocido';
    final description = parts.join(' ');
    final tunnelPrefix = tunnel == null || tunnel!.isEmpty ? '' : '${tunnel!}/';
    final suffix = extraInfo?.trim().isNotEmpty ?? false
        ? ' (${extraInfo!.trim()})'
        : '';
    return '$tunnelPrefix$description$suffix';
  }

  @override
  List<Object?> get props => [
    port,
    protocol,
    state,
    service,
    reason,
    product,
    version,
    extraInfo,
    osType,
    deviceType,
    tunnel,
    cpes,
    scripts,
  ];
}

/// Summary of ports that nmap did not report individually (`<extraports>`).
final class NmapExtraPorts extends Equatable {
  const NmapExtraPorts({
    required this.state,
    required this.count,
    this.protocol,
    this.reason,
  });

  final String state;
  final int count;
  final String? protocol;
  final String? reason;

  @override
  List<Object?> get props => [state, count, protocol, reason];
}

/// One operating-system class inside an `<osmatch>`.
final class NmapOsClass extends Equatable {
  const NmapOsClass({
    this.type,
    this.vendor,
    this.osFamily,
    this.osGen,
    this.accuracy,
    this.cpes = const [],
  });

  final String? type;
  final String? vendor;
  final String? osFamily;
  final String? osGen;
  final int? accuracy;
  final List<String> cpes;

  /// Compact one-line description, e.g. `Linux 5.X · vendor`.
  String get label {
    final parts = <String>[];
    for (final value in [type, osFamily, vendor, osGen]) {
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) continue;
      if (!parts.contains(trimmed)) parts.add(trimmed);
    }
    return parts.isEmpty ? 'Sin clasificar' : parts.join(' · ');
  }

  @override
  List<Object?> get props => [type, vendor, osFamily, osGen, accuracy, cpes];
}

/// One operating-system guess from `-O`.
final class NmapOsMatch extends Equatable {
  const NmapOsMatch({
    required this.name,
    required this.accuracy,
    this.classes = const [],
  });

  final String name;
  final int accuracy;
  final List<NmapOsClass> classes;

  /// Version reported by the first class that knows it, e.g. `5.X`.
  String? get versionLabel {
    for (final osClass in classes) {
      final version = osClass.osGen?.trim();
      if (version != null && version.isNotEmpty) return version;
    }
    return null;
  }

  @override
  List<Object?> get props => [name, accuracy, classes];
}

/// Broad OS family used to pick a representative icon in the result UI.
enum NmapOsFamily {
  windows,
  linux,
  macos,
  android,
  ios,
  unix,
  networkDevice,
  printer,
  embedded,
  unknown;

  /// Classifies free-form nmap OS strings (name, vendor, family, CPE…).
  static NmapOsFamily detect(Iterable<String?> values) {
    final text = values.whereType<String>().join(' ').toLowerCase();
    if (text.trim().isEmpty) return NmapOsFamily.unknown;

    if (text.contains('android')) return NmapOsFamily.android;
    if (text.contains('iphone') ||
        text.contains('ipad') ||
        text.contains('ios ') ||
        text.contains(' ios') ||
        text.endsWith('ios')) {
      return NmapOsFamily.ios;
    }
    if (text.contains('windows')) return NmapOsFamily.windows;
    if (text.contains('mac os') ||
        text.contains('macos') ||
        text.contains('darwin') ||
        text.contains('os x') ||
        text.contains('apple')) {
      return NmapOsFamily.macos;
    }
    if (text.contains('linux') ||
        text.contains('ubuntu') ||
        text.contains('debian') ||
        text.contains('raspbian') ||
        text.contains('centos') ||
        text.contains('fedora') ||
        text.contains('red hat') ||
        text.contains('openwrt')) {
      return NmapOsFamily.linux;
    }
    if (text.contains('printer') || text.contains('print server')) {
      return NmapOsFamily.printer;
    }
    if (text.contains('router') ||
        text.contains('switch') ||
        text.contains('firewall') ||
        text.contains('access point') ||
        text.contains('network device')) {
      return NmapOsFamily.networkDevice;
    }
    if (text.contains('embedded') ||
        text.contains('specialized') ||
        text.contains('voip') ||
        text.contains('phone') ||
        text.contains('camera') ||
        text.contains('media device')) {
      return NmapOsFamily.embedded;
    }
    if (text.contains('unix') ||
        text.contains('bsd') ||
        text.contains('solaris') ||
        text.contains('aix')) {
      return NmapOsFamily.unix;
    }
    return NmapOsFamily.unknown;
  }
}

/// Severity inferred from nmap NSE output (`Risk factor`, CVSS, …).
enum NmapVulnerabilitySeverity {
  critical(order: 0, label: 'Crítica'),
  high(order: 1, label: 'Alta'),
  medium(order: 2, label: 'Media'),
  low(order: 3, label: 'Baja'),
  unknown(order: 4, label: 'Sin clasificar');

  const NmapVulnerabilitySeverity({required this.order, required this.label});

  final int order;
  final String label;
}

/// A vulnerability-like finding from an NSE script (`vuln`, `vulners`, …).
final class NmapVulnerability extends Equatable {
  const NmapVulnerability({
    required this.scriptId,
    required this.title,
    required this.severity,
    this.cves = const [],
    this.details = '',
    this.port,
    this.protocol,
  });

  final String scriptId;
  final String title;
  final NmapVulnerabilitySeverity severity;
  final List<String> cves;
  final String details;
  final int? port;
  final String? protocol;

  /// Where the finding came from: the host itself or one of its ports.
  String get sourceLabel {
    if (port == null) return 'Host';
    return '$port/${protocol ?? 'tcp'}';
  }

  @override
  List<Object?> get props => [
    scriptId,
    title,
    severity,
    cves,
    details,
    port,
    protocol,
  ];
}

/// One hop of the traceroute (`--traceroute`).
final class NmapHop extends Equatable {
  const NmapHop({
    required this.ttl,
    required this.address,
    this.host,
    this.rtt,
  });

  final int ttl;
  final String address;
  final String? host;
  final double? rtt;

  @override
  List<Object?> get props => [ttl, address, host, rtt];
}

/// Everything nmap discovered about one host.
final class NmapHost extends Equatable {
  const NmapHost({
    required this.address,
    required this.status,
    this.addresses = const [],
    this.hostnames = const [],
    this.reason,
    this.ports = const [],
    this.extraPorts = const [],
    this.scripts = const [],
    this.osMatches = const [],
    this.trace = const [],
    this.uptimeSeconds,
    this.distance,
    this.latencyMs,
  });

  /// Primary address (IPv4/IPv6 when available, otherwise the first one).
  final String address;
  final NmapHostStatus status;
  final List<NmapAddress> addresses;
  final List<String> hostnames;
  final String? reason;
  final List<NmapPort> ports;
  final List<NmapExtraPorts> extraPorts;
  final List<NmapScript> scripts;
  final List<NmapOsMatch> osMatches;
  final List<NmapHop> trace;
  final int? uptimeSeconds;
  final int? distance;
  final double? latencyMs;

  bool get isUp => status == NmapHostStatus.up;

  /// Hostname when nmap resolved one; the address otherwise.
  String get displayName => hostnames.isEmpty ? address : hostnames.first;

  List<NmapPort> get openPorts =>
      ports.where((port) => port.isOpen).toList(growable: false);

  NmapAddress? get macAddress {
    for (final address in addresses) {
      if (address.type == 'mac') return address;
    }
    return null;
  }

  NmapOsMatch? get bestOs {
    if (osMatches.isEmpty) return null;
    var best = osMatches.first;
    for (final match in osMatches.skip(1)) {
      if (match.accuracy > best.accuracy) best = match;
    }
    return best;
  }

  String? get osLabel => bestOs?.name;

  /// Best-effort OS family used by the UI to choose an icon.
  NmapOsFamily get osFamily {
    final match = bestOs;
    if (match != null) {
      final family = NmapOsFamily.detect([
        match.name,
        for (final osClass in match.classes) ...[
          osClass.type,
          osClass.vendor,
          osClass.osFamily,
          osClass.osGen,
          ...osClass.cpes,
        ],
      ]);
      if (family != NmapOsFamily.unknown) return family;
    }
    return NmapOsFamily.detect([
      for (final port in ports) ...[port.osType, port.deviceType],
    ]);
  }

  /// Version of the best OS match, or the service OS hint as a fallback.
  String? get osVersionLabel {
    final version = bestOs?.versionLabel;
    if (version != null) return version;
    for (final port in ports) {
      final value = port.osType?.trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  /// Confirmed or likely vulnerabilities found in host/port NSE scripts.
  List<NmapVulnerability> get vulnerabilities {
    final found = <NmapVulnerability>[];
    for (final script in scripts) {
      final vulnerability = _vulnerabilityFrom(script);
      if (vulnerability != null) found.add(vulnerability);
    }
    for (final port in ports) {
      for (final script in port.scripts) {
        final vulnerability = _vulnerabilityFrom(
          script,
          port: port.port,
          protocol: port.protocol,
        );
        if (vulnerability != null) found.add(vulnerability);
      }
    }
    found.sort((a, b) {
      final bySeverity = a.severity.order.compareTo(b.severity.order);
      if (bySeverity != 0) return bySeverity;
      return a.scriptId.compareTo(b.scriptId);
    });
    return found;
  }

  /// Distinct CVEs reported on this host, preserving sorted order.
  List<String> get cves {
    final values = <String>{};
    for (final vulnerability in vulnerabilities) {
      values.addAll(vulnerability.cves);
    }
    final list = values.toList()..sort();
    return list;
  }

  @override
  List<Object?> get props => [
    address,
    status,
    addresses,
    hostnames,
    reason,
    ports,
    extraPorts,
    scripts,
    osMatches,
    trace,
    uptimeSeconds,
    distance,
    latencyMs,
  ];
}

/// Run-level totals from `<runstats>`.
final class NmapRunStats extends Equatable {
  const NmapRunStats({
    this.elapsedSeconds,
    this.exitCode,
    this.hostsUp = 0,
    this.hostsDown = 0,
    this.hostsTotal = 0,
  });

  final int? elapsedSeconds;
  final int? exitCode;
  final int hostsUp;
  final int hostsDown;
  final int hostsTotal;

  @override
  List<Object?> get props => [
    elapsedSeconds,
    exitCode,
    hostsUp,
    hostsDown,
    hostsTotal,
  ];
}

/// Parsed nmap XML report used to navigate discoveries like Zenmap.
final class NmapScanReport extends Equatable {
  const NmapScanReport({
    required this.hosts,
    this.stats = const NmapRunStats(),
    this.commandLine,
    this.startedAt,
    this.finishedAt,
  });

  final List<NmapHost> hosts;
  final NmapRunStats stats;
  final String? commandLine;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  /// Reachable hosts, preserving nmap order.
  List<NmapHost> get upHosts =>
      hosts.where((host) => host.isUp).toList(growable: false);

  /// Hosts worth inspecting. When nothing responded, keep the down hosts so
  /// the operator still sees what was scanned.
  List<NmapHost> get visibleHosts {
    final up = upHosts;
    return up.isEmpty ? hosts : up;
  }

  int get openPortCount {
    var total = 0;
    for (final host in visibleHosts) {
      total += host.openPorts.length;
    }
    return total;
  }

  @override
  List<Object?> get props => [hosts, stats, commandLine, startedAt, finishedAt];
}

final RegExp _cvePattern = RegExp(r'CVE-\d{4}-\d{4,}', caseSensitive: false);
final RegExp _riskPattern = RegExp(
  r'Risk factor:\s*([A-Za-z]+)',
  caseSensitive: false,
);
final RegExp _titlePattern = RegExp(r'Title:\s*(.+)', caseSensitive: false);
final RegExp _notVulnerablePattern = RegExp(
  r'not\s+vulnerable',
  caseSensitive: false,
);
final RegExp _vulnerablePattern = RegExp(
  r'\bvulnerable\b',
  caseSensitive: false,
);
final RegExp _vulnScriptPattern = RegExp(
  r'vuln|exploit|heartbleed|poodle|shellshock|ms\d{2}-\d{3}|ccs-injection',
  caseSensitive: false,
);

NmapVulnerability? _vulnerabilityFrom(
  NmapScript script, {
  int? port,
  String? protocol,
}) {
  final output = script.output.trim();
  if (output.isEmpty) return null;

  final lower = output.toLowerCase();
  final notVulnerable = _notVulnerablePattern.hasMatch(lower);
  final positive = _vulnerablePattern.hasMatch(
    lower.replaceAll(_notVulnerablePattern, ' '),
  );
  final cves = <String>{
    for (final match in _cvePattern.allMatches(output))
      match.group(0)!.toUpperCase(),
  }.toList()..sort();
  final looksLikeVulnScript = _vulnScriptPattern.hasMatch(script.id);
  final foundEvidence =
      looksLikeVulnScript &&
      (lower.contains('found') ||
          lower.contains('exploitable') ||
          lower.contains('state: vulnerable'));

  if (notVulnerable && !positive) return null;
  if (!positive && cves.isEmpty && !foundEvidence) return null;

  final risk = _riskPattern.firstMatch(output)?.group(1)?.trim().toLowerCase();
  final severity = switch (risk) {
    'critical' => NmapVulnerabilitySeverity.critical,
    'high' => NmapVulnerabilitySeverity.high,
    'medium' => NmapVulnerabilitySeverity.medium,
    'low' => NmapVulnerabilitySeverity.low,
    _ => NmapVulnerabilitySeverity.unknown,
  };
  final title = _titlePattern.firstMatch(output)?.group(1)?.trim();
  final effectiveTitle = title == null || title.isEmpty
      ? (script.id.toLowerCase() == 'vulners' && cves.isNotEmpty
            ? 'CVEs detectados'
            : script.id)
      : title;

  return NmapVulnerability(
    scriptId: script.id,
    title: effectiveTitle,
    severity: severity,
    cves: cves,
    details: output,
    port: port,
    protocol: protocol,
  );
}
