import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

/// How a persisted scan ended.
enum NmapScanOutcome { completed, failed, cancelled, timedOut }

/// One saved nmap scan, including its parsed discoveries.
///
/// Stored in Hive as a plain JSON-like map so old documents remain readable
/// after the UI evolves.
final class NmapScanRecord extends Equatable {
  const NmapScanRecord({
    required this.id,
    required this.command,
    required this.targets,
    required this.outcome,
    required this.startedAt,
    required this.finishedAt,
    required this.duration,
    required this.savedAt,
    this.exitCode,
    this.report,
  });

  final String id;
  final String command;
  final List<String> targets;
  final NmapScanOutcome outcome;
  final DateTime startedAt;
  final DateTime finishedAt;
  final Duration duration;
  final DateTime savedAt;
  final int? exitCode;
  final NmapScanReport? report;

  String get network => targets.isEmpty ? '—' : targets.join(', ');

  int get hostCount => report?.visibleHosts.length ?? 0;

  int get openPortCount => report?.openPortCount ?? 0;

  NmapScanRecord withReport(NmapScanReport? report) {
    return NmapScanRecord(
      id: id,
      command: command,
      targets: targets,
      outcome: outcome,
      startedAt: startedAt,
      finishedAt: finishedAt,
      duration: duration,
      savedAt: savedAt,
      exitCode: exitCode,
      report: report,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': 1,
      'id': id,
      'command': command,
      'targets': targets,
      'outcome': outcome.name,
      'exitCode': exitCode,
      'startedAt': _dateString(startedAt),
      'finishedAt': _dateString(finishedAt),
      'durationMs': duration.inMilliseconds,
      'savedAt': _dateString(savedAt),
      'report': report == null ? null : _reportToMap(report!),
    };
  }

  static NmapScanRecord? fromMap(Object? raw) {
    final map = _asMap(raw);
    if (map == null) return null;

    final id = _string(map['id']);
    final command = _string(map['command']);
    final startedAt = _date(map['startedAt']);
    final finishedAt = _date(map['finishedAt']);
    final savedAt = _date(map['savedAt']);
    if (id == null ||
        command == null ||
        startedAt == null ||
        finishedAt == null ||
        savedAt == null) {
      return null;
    }

    final targets = <String>[];
    for (final target in _asList(map['targets'])) {
      final value = _string(target);
      if (value != null) targets.add(value);
    }

    return NmapScanRecord(
      id: id,
      command: command,
      targets: targets,
      outcome: _outcome(map['outcome']),
      startedAt: startedAt,
      finishedAt: finishedAt,
      duration: Duration(milliseconds: _int(map['durationMs']) ?? 0),
      savedAt: savedAt,
      exitCode: _int(map['exitCode']),
      report: _reportFromMap(map['report']),
    );
  }

  @override
  List<Object?> get props => [
    id,
    command,
    targets,
    outcome,
    startedAt,
    finishedAt,
    duration,
    savedAt,
    exitCode,
    report,
  ];
}

Map<String, dynamic>? _asMap(Object? raw) {
  if (raw is! Map) return null;
  return {for (final entry in raw.entries) '${entry.key}': entry.value};
}

List<Object?> _asList(Object? raw) => raw is List ? raw : const [];

String? _string(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw');
}

double? _double(Object? raw) {
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  return double.tryParse('$raw');
}

DateTime? _date(Object? raw) {
  final value = _string(raw);
  return value == null ? null : DateTime.tryParse(value);
}

String? _dateString(DateTime? value) => value?.toUtc().toIso8601String();

NmapScanOutcome _outcome(Object? raw) {
  final name = _string(raw);
  for (final outcome in NmapScanOutcome.values) {
    if (outcome.name == name) return outcome;
  }
  return NmapScanOutcome.failed;
}

Map<String, dynamic> _reportToMap(NmapScanReport report) {
  return {
    'commandLine': report.commandLine,
    'startedAt': _dateString(report.startedAt),
    'finishedAt': _dateString(report.finishedAt),
    'stats': _statsToMap(report.stats),
    'hosts': [for (final host in report.hosts) _hostToMap(host)],
  };
}

NmapScanReport? _reportFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return null;
  final hosts = <NmapHost>[];
  for (final item in _asList(map['hosts'])) {
    final host = _hostFromMap(item);
    if (host != null) hosts.add(host);
  }
  return NmapScanReport(
    hosts: hosts,
    stats: _statsFromMap(map['stats']),
    commandLine: _string(map['commandLine']),
    startedAt: _date(map['startedAt']),
    finishedAt: _date(map['finishedAt']),
  );
}

Map<String, dynamic> _statsToMap(NmapRunStats stats) {
  return {
    'elapsedSeconds': stats.elapsedSeconds,
    'exitCode': stats.exitCode,
    'hostsUp': stats.hostsUp,
    'hostsDown': stats.hostsDown,
    'hostsTotal': stats.hostsTotal,
  };
}

NmapRunStats _statsFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return const NmapRunStats();
  return NmapRunStats(
    elapsedSeconds: _int(map['elapsedSeconds']),
    exitCode: _int(map['exitCode']),
    hostsUp: _int(map['hostsUp']) ?? 0,
    hostsDown: _int(map['hostsDown']) ?? 0,
    hostsTotal: _int(map['hostsTotal']) ?? 0,
  );
}

Map<String, dynamic> _hostToMap(NmapHost host) {
  return {
    'address': host.address,
    'status': host.status.name,
    'addresses': [for (final address in host.addresses) _addressToMap(address)],
    'hostnames': host.hostnames,
    'reason': host.reason,
    'ports': [for (final port in host.ports) _portToMap(port)],
    'extraPorts': [
      for (final extra in host.extraPorts) _extraPortsToMap(extra),
    ],
    'scripts': [for (final script in host.scripts) _scriptToMap(script)],
    'osMatches': [for (final match in host.osMatches) _osMatchToMap(match)],
    'trace': [for (final hop in host.trace) _hopToMap(hop)],
    'uptimeSeconds': host.uptimeSeconds,
    'distance': host.distance,
    'latencyMs': host.latencyMs,
  };
}

NmapHost? _hostFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return null;
  final address = _string(map['address']);
  if (address == null) return null;

  final hostnames = <String>[];
  for (final item in _asList(map['hostnames'])) {
    final value = _string(item);
    if (value != null) hostnames.add(value);
  }

  final ports = <NmapPort>[];
  for (final item in _asList(map['ports'])) {
    final port = _portFromMap(item);
    if (port != null) ports.add(port);
  }

  final extraPorts = <NmapExtraPorts>[
    for (final item in _asList(map['extraPorts'])) _extraPortsFromMap(item),
  ];
  final scripts = <NmapScript>[
    for (final item in _asList(map['scripts'])) _scriptFromMap(item),
  ];
  final osMatches = <NmapOsMatch>[];
  for (final item in _asList(map['osMatches'])) {
    final match = _osMatchFromMap(item);
    if (match != null) osMatches.add(match);
  }
  final addresses = <NmapAddress>[];
  for (final item in _asList(map['addresses'])) {
    final parsed = _addressFromMap(item);
    if (parsed != null) addresses.add(parsed);
  }
  final trace = <NmapHop>[
    for (final item in _asList(map['trace'])) _hopFromMap(item),
  ];

  return NmapHost(
    address: address,
    status: _hostStatus(map['status']),
    addresses: addresses,
    hostnames: hostnames,
    reason: _string(map['reason']),
    ports: ports,
    extraPorts: extraPorts,
    scripts: scripts,
    osMatches: osMatches,
    trace: trace,
    uptimeSeconds: _int(map['uptimeSeconds']),
    distance: _int(map['distance']),
    latencyMs: _double(map['latencyMs']),
  );
}

NmapHostStatus _hostStatus(Object? raw) {
  return switch (_string(raw)) {
    'up' => NmapHostStatus.up,
    'down' => NmapHostStatus.down,
    _ => NmapHostStatus.unknown,
  };
}

Map<String, dynamic> _addressToMap(NmapAddress address) {
  return {
    'address': address.address,
    'type': address.type,
    'vendor': address.vendor,
  };
}

NmapAddress? _addressFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return null;
  final address = _string(map['address']);
  if (address == null) return null;
  return NmapAddress(
    address: address,
    type: _string(map['type']) ?? 'unknown',
    vendor: _string(map['vendor']),
  );
}

Map<String, dynamic> _portToMap(NmapPort port) {
  return {
    'port': port.port,
    'protocol': port.protocol,
    'state': port.state,
    'service': port.service,
    'reason': port.reason,
    'product': port.product,
    'version': port.version,
    'extraInfo': port.extraInfo,
    'osType': port.osType,
    'deviceType': port.deviceType,
    'tunnel': port.tunnel,
    'cpes': port.cpes,
    'scripts': [for (final script in port.scripts) _scriptToMap(script)],
  };
}

NmapPort? _portFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return null;
  final port = _int(map['port']);
  if (port == null) return null;
  final cpes = <String>[];
  for (final item in _asList(map['cpes'])) {
    final value = _string(item);
    if (value != null) cpes.add(value);
  }
  return NmapPort(
    port: port,
    protocol: _string(map['protocol']) ?? 'tcp',
    state: _string(map['state']) ?? 'unknown',
    service: _string(map['service']) ?? '',
    reason: _string(map['reason']),
    product: _string(map['product']),
    version: _string(map['version']),
    extraInfo: _string(map['extraInfo']),
    osType: _string(map['osType']),
    deviceType: _string(map['deviceType']),
    tunnel: _string(map['tunnel']),
    cpes: cpes,
    scripts: [for (final item in _asList(map['scripts'])) _scriptFromMap(item)],
  );
}

Map<String, dynamic> _extraPortsToMap(NmapExtraPorts extra) {
  return {
    'state': extra.state,
    'count': extra.count,
    'protocol': extra.protocol,
    'reason': extra.reason,
  };
}

NmapExtraPorts _extraPortsFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) {
    return const NmapExtraPorts(state: 'unknown', count: 0);
  }
  return NmapExtraPorts(
    state: _string(map['state']) ?? 'unknown',
    count: _int(map['count']) ?? 0,
    protocol: _string(map['protocol']),
    reason: _string(map['reason']),
  );
}

Map<String, dynamic> _scriptToMap(NmapScript script) {
  return {'id': script.id, 'output': script.output};
}

NmapScript _scriptFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return const NmapScript(id: 'script', output: '');
  return NmapScript(
    id: _string(map['id']) ?? 'script',
    output: _string(map['output']) ?? '',
  );
}

Map<String, dynamic> _osMatchToMap(NmapOsMatch match) {
  return {
    'name': match.name,
    'accuracy': match.accuracy,
    'classes': [for (final item in match.classes) _osClassToMap(item)],
  };
}

NmapOsMatch? _osMatchFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return null;
  final name = _string(map['name']);
  if (name == null) return null;
  return NmapOsMatch(
    name: name,
    accuracy: _int(map['accuracy']) ?? 0,
    classes: [
      for (final item in _asList(map['classes'])) _osClassFromMap(item),
    ],
  );
}

Map<String, dynamic> _osClassToMap(NmapOsClass osClass) {
  return {
    'type': osClass.type,
    'vendor': osClass.vendor,
    'osFamily': osClass.osFamily,
    'osGen': osClass.osGen,
    'accuracy': osClass.accuracy,
    'cpes': osClass.cpes,
  };
}

NmapOsClass _osClassFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return const NmapOsClass();
  final cpes = <String>[];
  for (final item in _asList(map['cpes'])) {
    final value = _string(item);
    if (value != null) cpes.add(value);
  }
  return NmapOsClass(
    type: _string(map['type']),
    vendor: _string(map['vendor']),
    osFamily: _string(map['osFamily']),
    osGen: _string(map['osGen']),
    accuracy: _int(map['accuracy']),
    cpes: cpes,
  );
}

Map<String, dynamic> _hopToMap(NmapHop hop) {
  return {
    'ttl': hop.ttl,
    'address': hop.address,
    'host': hop.host,
    'rtt': hop.rtt,
  };
}

NmapHop _hopFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return const NmapHop(ttl: 0, address: '?');
  return NmapHop(
    ttl: _int(map['ttl']) ?? 0,
    address: _string(map['address']) ?? '?',
    host: _string(map['host']),
    rtt: _double(map['rtt']),
  );
}
