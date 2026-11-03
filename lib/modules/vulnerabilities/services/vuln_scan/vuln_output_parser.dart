import 'dart:convert';

import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_command_spec.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_web_page.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_finding_mapper.dart';

/// Traduce la salida de cada herramienta al modelo del módulo.
final class VulnOutputParser {
  const VulnOutputParser({
    required INmapReportParser nmapParser,
    VulnFindingMapper mapper = const VulnFindingMapper(),
  }) : _nmapParser = nmapParser,
       _mapper = mapper;

  final INmapReportParser _nmapParser;
  final VulnFindingMapper _mapper;

  VulnScanResult parse(
    VulnReportFormat format,
    String output, {
    String hostHint = '',
    int? portHint,
  }) {
    if (output.trim().isEmpty) return VulnScanResult.empty;
    return switch (format) {
      VulnReportFormat.naabuJsonl => _parseNaabu(output),
      VulnReportFormat.nucleiJsonl => _parseNuclei(output, hostHint: hostHint),
      VulnReportFormat.niktoJson => _parseNikto(
        output,
        hostHint: hostHint,
        portHint: portHint,
      ),
      VulnReportFormat.wapitiJson => _parseWapiti(
        output,
        hostHint: hostHint,
        portHint: portHint,
      ),
      VulnReportFormat.nmapXml => _parseNmap(output),
      VulnReportFormat.none => VulnScanResult.empty,
    };
  }

  VulnScanResult _parseNaabu(String output) {
    final ports = <int>{};
    for (final line in const LineSplitter().convert(output)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          final value = decoded['port'];
          final port = value is int ? value : int.tryParse('$value');
          if (port != null && port > 0 && port <= 65535) ports.add(port);
          continue;
        }
      } on FormatException {
        // Fallback: host:port en texto plano.
      }
      final match = RegExp(r':(\d{1,5})$').firstMatch(trimmed);
      final port = match == null ? null : int.tryParse(match.group(1)!);
      if (port != null && port > 0 && port <= 65535) ports.add(port);
    }
    final sorted = ports.toList()..sort();
    return VulnScanResult(openPorts: List<int>.unmodifiable(sorted));
  }

  VulnScanResult _parseNuclei(String output, {required String hostHint}) {
    final findings = <VulnFinding>[];
    final pages = <VulnWebPage>[];
    for (final line in const LineSplitter().convert(output)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      Map<String, dynamic>? json;
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        json = null;
      }
      if (json == null) continue;

      final info = _asMap(json['info']);
      if (info == null) continue;
      final name = _text(info['name']) ?? 'hallazgo';
      final severity = _severity(_text(info['severity']));
      final templateId = _text(json['template-id']) ?? 'nuclei';
      final matchedAt =
          _text(json['matched-at']) ??
          _text(json['host']) ??
          _text(json['url']);
      final parsed = _parseUrl(
        matchedAt,
        hostHint: hostHint,
        fallbackPort: _int(json['port']),
      );
      final host = parsed?.host ?? hostHint;
      final port = parsed?.port;
      final cves = _cvesFrom(info['classification']);
      final classification = _asMap(info['classification']);
      final description = _text(info['description']);
      final tags = _tags(info['tags']);

      findings.add(
        VulnFinding(
          host: host,
          port: port,
          protocol: parsed?.scheme,
          scriptId: 'nuclei:$templateId',
          title: 'Nuclei: $name',
          severity: severity,
          cves: cves,
          details: <String>[
            if (matchedAt != null) 'Objetivo: $matchedAt',
            ?description,
            if (tags.isNotEmpty) 'Tags: ${tags.join(', ')}',
            if (classification != null && classification.isNotEmpty)
              'Clasificación: $classification',
          ].join('\n'),
        ),
      );
      if (parsed != null) {
        pages.add(_pageFrom(parsed, source: 'nuclei'));
      }
    }
    return VulnScanResult(
      findings: List<VulnFinding>.unmodifiable(findings),
      webPages: List<VulnWebPage>.unmodifiable(pages),
    );
  }

  VulnScanResult _parseNikto(
    String output, {
    required String hostHint,
    int? portHint,
  }) {
    final root = _decodeJson(output);
    if (root == null) return VulnScanResult.empty;

    final hosts = root is List ? root : <Object?>[root];
    final findings = <VulnFinding>[];
    final pages = <VulnWebPage>[];

    for (final item in hosts) {
      final hostMap = _asMap(item);
      if (hostMap == null) continue;
      final host = _text(hostMap['host']) ?? hostHint;
      final port = _int(hostMap['port']) ?? portHint ?? 80;
      final banner = _text(hostMap['banner']);
      final ssl = hostMap['ssl'];
      final scheme = ssl == true || _text(ssl)?.toLowerCase() == 'yes'
          ? 'https'
          : 'http';
      final parsed = _ParsedUrl(
        url: _urlFor(host, port, scheme),
        host: host,
        port: port,
        scheme: scheme,
      );
      pages.add(_pageFrom(parsed, server: banner, source: 'nikto'));

      final items = hostMap['items'];
      if (items is! List) continue;
      for (final rawItem in items) {
        final map = _asMap(rawItem);
        if (map == null) continue;
        final message = _text(map['msg']) ?? 'Hallazgo Nikto';
        final uri = _text(map['uri']) ?? '/';
        final url = _urlFor(host, port, scheme, path: uri);
        final id = _text(map['id']) ?? 'nikto';
        final references = _text(map['references']) ?? '';
        final titleSuffix = uri == '/' ? '' : ' ($uri)';
        findings.add(
          VulnFinding(
            host: host,
            port: port,
            protocol: scheme,
            scriptId: 'nikto:$id',
            title: 'Nikto: $message$titleSuffix',
            severity: _niktoSeverity(message),
            cves: _cvesFromText('$message $references'),
            details: <String>[
              'URL: $url',
              if (message.isNotEmpty) message,
              if (references.isNotEmpty) 'Referencias: $references',
            ].join('\n'),
          ),
        );
      }
    }

    return VulnScanResult(
      findings: List<VulnFinding>.unmodifiable(findings),
      webPages: List<VulnWebPage>.unmodifiable(pages),
    );
  }

  VulnScanResult _parseWapiti(
    String output, {
    required String hostHint,
    int? portHint,
  }) {
    final root = _decodeJson(output);
    if (root is! Map) return VulnScanResult.empty;

    final findings = <VulnFinding>[];
    final pages = <VulnWebPage>[];
    final vulnerabilities = _asMap(root['vulnerabilities']);
    if (vulnerabilities != null) {
      for (final entry in vulnerabilities.entries) {
        final category = entry.key;
        final items = entry.value;
        if (items is! List) continue;
        for (final rawItem in items) {
          final item = _asMap(rawItem);
          if (item == null) continue;
          final info = _text(item['info']) ?? category;
          final curl = _text(item['curl']) ?? '';
          final parsed = _parseUrl(
            _firstUrl(curl),
            hostHint: hostHint,
            fallbackPort: portHint,
          );
          final host = parsed?.host ?? hostHint;
          final port = parsed?.port;
          final module = _text(item['module']) ?? category;
          final parameter = _text(item['parameter']);
          findings.add(
            VulnFinding(
              host: host,
              port: port,
              protocol: parsed?.scheme,
              scriptId: 'wapiti:$module',
              title:
                  'Wapiti: $category${parameter == null ? '' : ' · $parameter'}',
              severity: _wapitiSeverity(item['level']),
              cves: _cvesFromText(info),
              details: <String>[
                if (info.isNotEmpty) info,
                if (_text(item['parameter']) != null)
                  'Parámetro: ${_text(item['parameter'])}',
                if (_text(item['method']) != null)
                  'Método: ${_text(item['method'])}',
                if (curl.isNotEmpty) 'Petición: $curl',
              ].join('\n'),
            ),
          );
          if (parsed != null) pages.add(_pageFrom(parsed, source: 'wapiti'));
        }
      }
    }

    final infos = _asMap(root['infos']);
    if (infos != null) {
      for (final entry in infos.entries) {
        final items = entry.value;
        if (items is! List) continue;
        for (final rawItem in items) {
          final item = _asMap(rawItem);
          if (item == null) continue;
          final curl = _text(item['curl']) ?? '';
          final parsed = _parseUrl(
            _firstUrl(curl),
            hostHint: hostHint,
            fallbackPort: portHint,
          );
          if (parsed != null) pages.add(_pageFrom(parsed, source: 'wapiti'));
        }
      }
    }

    return VulnScanResult(
      findings: List<VulnFinding>.unmodifiable(findings),
      webPages: List<VulnWebPage>.unmodifiable(pages),
    );
  }

  VulnScanResult _parseNmap(String output) {
    final parsed = _nmapParser.parse(ParseNmapReportInput(output));
    if (parsed is! ParseNmapReportSuccess) return VulnScanResult.empty;
    final report = parsed.report;
    final findings = _mapper.map(report.hosts);
    final ports = <int>{};
    final pages = <VulnWebPage>[];
    for (final host in report.visibleHosts) {
      for (final port in host.openPorts) {
        ports.add(port.port);
        final service = '${port.service} ${port.product ?? ''}'.toLowerCase();
        final looksWeb =
            service.contains('http') ||
            service.contains('apache') ||
            service.contains('nginx') ||
            service.contains('tomcat') ||
            service.contains('jetty') ||
            service.contains('iis');
        if (!looksWeb) continue;
        final scheme = service.contains('https') || port.tunnel == 'ssl'
            ? 'https'
            : 'http';
        pages.add(
          VulnWebPage(
            url: _urlFor(host.address, port.port, scheme),
            host: host.address,
            port: port.port,
            scheme: scheme,
            server: port.serviceLabel,
            source: 'nmap',
          ),
        );
      }
    }
    final sortedPorts = ports.toList()..sort();
    return VulnScanResult(
      findings: findings,
      webPages: List<VulnWebPage>.unmodifiable(pages),
      openPorts: List<int>.unmodifiable(sortedPorts),
    );
  }

  Object? _decodeJson(String output) {
    try {
      return jsonDecode(output);
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic>? _asMap(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return {for (final entry in raw.entries) '${entry.key}': entry.value};
    }
    return null;
  }

  String? _text(Object? raw) {
    final value = raw?.toString().trim();
    return value == null || value.isEmpty ? null : value;
  }

  int? _int(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse('${raw ?? ''}');
  }

  List<String> _tags(Object? raw) {
    if (raw is List) {
      return [
        for (final item in raw)
          if (_text(item) != null) _text(item)!,
      ];
    }
    final text = _text(raw);
    return text == null
        ? const []
        : text.split(',').map((e) => e.trim()).toList();
  }

  List<String> _cvesFrom(Object? classification) {
    final map = _asMap(classification);
    if (map == null) return const [];
    final values = <String>{};
    for (final key in const ['cve-id', 'cve', 'cves']) {
      final raw = map[key];
      if (raw is List) {
        for (final item in raw) {
          final text = _text(item);
          if (text != null) values.add(text.toUpperCase());
        }
      } else {
        final text = _text(raw);
        if (text != null) {
          for (final cve in _cvesFromText(text)) {
            values.add(cve);
          }
        }
      }
    }
    final sorted = values.toList()..sort();
    return List<String>.unmodifiable(sorted);
  }

  List<String> _cvesFromText(String text) {
    final values = <String>{
      for (final match in RegExp(
        r'CVE-\d{4}-\d{4,}',
        caseSensitive: false,
      ).allMatches(text))
        match.group(0)!.toUpperCase(),
    }.toList()..sort();
    return List<String>.unmodifiable(values);
  }

  VulnSeverity _severity(String? raw) {
    return switch (raw?.toLowerCase()) {
      'critical' => VulnSeverity.critical,
      'high' => VulnSeverity.high,
      'medium' || 'moderate' => VulnSeverity.medium,
      'low' => VulnSeverity.low,
      'info' || 'informational' => VulnSeverity.none,
      _ => VulnSeverity.unknown,
    };
  }

  VulnSeverity _niktoSeverity(String message) {
    final text = message.toLowerCase();
    if (RegExp(
      r'(sql injection|cross.site|xss|remote code|command execution|'
      r'directory traversal|file inclusion|buffer overflow|authentication '
      r'bypass|default password|vulnerable)',
    ).hasMatch(text)) {
      return VulnSeverity.high;
    }
    if (RegExp(
      r'(outdated|default|admin|backup|config|directory listing|information '
      r'disclosure|header|cookie|ssl|tls)',
    ).hasMatch(text)) {
      return VulnSeverity.medium;
    }
    return VulnSeverity.low;
  }

  VulnSeverity _wapitiSeverity(Object? raw) {
    final level = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
    return switch (level) {
      4 => VulnSeverity.critical,
      3 => VulnSeverity.high,
      2 => VulnSeverity.medium,
      1 => VulnSeverity.low,
      _ => VulnSeverity.none,
    };
  }

  VulnWebPage _pageFrom(
    _ParsedUrl parsed, {
    String? server,
    String? title,
    int? statusCode,
    required String source,
  }) {
    return VulnWebPage(
      url: parsed.url,
      host: parsed.host,
      port: parsed.port,
      scheme: parsed.scheme,
      server: server,
      title: title,
      statusCode: statusCode,
      source: source,
    );
  }

  _ParsedUrl? _parseUrl(
    String? raw, {
    required String hostHint,
    int? fallbackPort,
  }) {
    final text = raw?.trim();
    if (text == null || text.isEmpty) {
      if (hostHint.isEmpty) return null;
      final port = fallbackPort ?? 80;
      return _ParsedUrl(
        url: _urlFor(hostHint, port, 'http'),
        host: hostHint,
        port: port,
        scheme: 'http',
      );
    }
    final withScheme = text.contains('://') ? text : 'http://$text';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || uri.host.isEmpty) {
      if (hostHint.isEmpty) return null;
      final port = fallbackPort ?? 80;
      return _ParsedUrl(
        url: _urlFor(hostHint, port, 'http'),
        host: hostHint,
        port: port,
        scheme: 'http',
      );
    }
    final scheme = uri.scheme == 'https' ? 'https' : 'http';
    final port = uri.hasPort ? uri.port : (scheme == 'https' ? 443 : 80);
    return _ParsedUrl(
      url: uri.toString(),
      host: uri.host,
      port: port,
      scheme: scheme,
    );
  }

  String? _firstUrl(String text) {
    final match = RegExp(r'''https?://[^\s"'<>]+''').firstMatch(text);
    return match?.group(0);
  }

  String _urlFor(String host, int port, String scheme, {String path = '/'}) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final defaultPort =
        (scheme == 'http' && port == 80) || (scheme == 'https' && port == 443);
    return defaultPort
        ? '$scheme://$host$normalizedPath'
        : '$scheme://$host:$port$normalizedPath';
  }
}

final class _ParsedUrl {
  const _ParsedUrl({
    required this.url,
    required this.host,
    required this.port,
    required this.scheme,
  });

  final String url;
  final String host;
  final int port;
  final String scheme;
}
