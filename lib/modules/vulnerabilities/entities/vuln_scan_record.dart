import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_web_page.dart';

/// Cómo terminó una corrida de detección o explotación.
enum VulnRunOutcome { completed, failed, cancelled, blocked }

/// Corrida persistida en la caja Hive `vulnerability_scans`.
///
/// Se guarda como mapa JSON-like para tolerar documentos antiguos cuando la UI
/// evolucione.
final class VulnScanRecord extends Equatable {
  const VulnScanRecord({
    required this.id,
    required this.tool,
    required this.target,
    required this.startedAt,
    this.finishedAt,
    required this.outcome,
    this.findings = const [],
    this.webPages = const [],
    this.logExcerpt,
    this.authorizationConfirmedAt,
  });

  final String id;

  /// Identificador de la herramienta (`nmapVulners`, `openVas`, `metasploit`, …).
  final String tool;

  /// Objetivo en texto IPv4 (`VulnTarget.toNmapText()`).
  final String target;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final VulnRunOutcome outcome;
  final List<VulnFinding> findings;
  final List<VulnWebPage> webPages;

  /// Cola del log, ya sanitizada y truncada por el servicio.
  final String? logExcerpt;
  final DateTime? authorizationConfirmedAt;

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': 1,
      'id': id,
      'tool': tool,
      'target': target,
      'startedAt': _dateString(startedAt),
      'finishedAt': _dateString(finishedAt),
      'outcome': outcome.name,
      'findings': [for (final finding in findings) _findingToMap(finding)],
      'webPages': [for (final page in webPages) _webPageToMap(page)],
      'logExcerpt': logExcerpt,
      'authorizationConfirmedAt': _dateString(authorizationConfirmedAt),
    };
  }

  /// Tolerante: devuelve `null` sólo si faltan los campos imprescindibles.
  static VulnScanRecord? fromMap(Object? raw) {
    final map = _asMap(raw);
    if (map == null) return null;

    final id = _string(map['id']);
    final tool = _string(map['tool']);
    final target = _string(map['target']);
    final startedAt = _date(map['startedAt']);
    if (id == null || tool == null || target == null || startedAt == null) {
      return null;
    }

    final findings = <VulnFinding>[];
    for (final item in _asList(map['findings'])) {
      final finding = _findingFromMap(item);
      if (finding != null) findings.add(finding);
    }
    final webPages = <VulnWebPage>[];
    for (final item in _asList(map['webPages'])) {
      final page = _webPageFromMap(item);
      if (page != null) webPages.add(page);
    }

    return VulnScanRecord(
      id: id,
      tool: tool,
      target: target,
      startedAt: startedAt,
      finishedAt: _date(map['finishedAt']),
      outcome: _outcome(map['outcome']),
      findings: findings,
      webPages: webPages,
      logExcerpt: _string(map['logExcerpt']),
      authorizationConfirmedAt: _date(map['authorizationConfirmedAt']),
    );
  }

  @override
  List<Object?> get props => [
    id,
    tool,
    target,
    startedAt,
    finishedAt,
    outcome,
    findings,
    webPages,
    logExcerpt,
    authorizationConfirmedAt,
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

DateTime? _date(Object? raw) {
  final value = _string(raw);
  return value == null ? null : DateTime.tryParse(value);
}

String? _dateString(DateTime? value) => value?.toUtc().toIso8601String();

VulnRunOutcome _outcome(Object? raw) {
  final name = _string(raw);
  for (final outcome in VulnRunOutcome.values) {
    if (outcome.name == name) return outcome;
  }
  return VulnRunOutcome.failed;
}

VulnSeverity _severity(Object? raw) {
  final name = _string(raw);
  for (final severity in VulnSeverity.values) {
    if (severity.name == name) return severity;
  }
  return VulnSeverity.unknown;
}

Map<String, dynamic> _findingToMap(VulnFinding finding) {
  return {
    'host': finding.host,
    'port': finding.port,
    'protocol': finding.protocol,
    'scriptId': finding.scriptId,
    'title': finding.title,
    'severity': finding.severity.name,
    'cves': finding.cves,
    'details': finding.details,
  };
}

Map<String, dynamic> _webPageToMap(VulnWebPage page) {
  return {
    'url': page.url,
    'host': page.host,
    'port': page.port,
    'scheme': page.scheme,
    'statusCode': page.statusCode,
    'server': page.server,
    'title': page.title,
    'source': page.source,
  };
}

VulnWebPage? _webPageFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return null;
  final url = _string(map['url']);
  final host = _string(map['host']);
  final scheme = _string(map['scheme']);
  final port = _int(map['port']);
  if (url == null || host == null || scheme == null || port == null) {
    return null;
  }
  return VulnWebPage(
    url: url,
    host: host,
    port: port,
    scheme: scheme,
    statusCode: _int(map['statusCode']),
    server: _string(map['server']),
    title: _string(map['title']),
    source: _string(map['source']) ?? 'web-probe',
  );
}

VulnFinding? _findingFromMap(Object? raw) {
  final map = _asMap(raw);
  if (map == null) return null;

  final host = _string(map['host']);
  final scriptId = _string(map['scriptId']);
  final title = _string(map['title']);
  if (host == null || scriptId == null || title == null) return null;

  final cves = <String>[];
  for (final item in _asList(map['cves'])) {
    final value = _string(item);
    if (value != null) cves.add(value);
  }

  return VulnFinding(
    host: host,
    port: _int(map['port']),
    protocol: _string(map['protocol']),
    scriptId: scriptId,
    title: title,
    severity: _severity(map['severity']),
    cves: cves,
    details: _string(map['details']) ?? '',
  );
}
