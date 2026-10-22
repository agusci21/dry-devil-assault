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

  @override
  List<Object?> get props => [name, accuracy, classes];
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

  NmapOsMatch? get bestOs => osMatches.isEmpty ? null : osMatches.first;

  String? get osLabel => bestOs?.name;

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
