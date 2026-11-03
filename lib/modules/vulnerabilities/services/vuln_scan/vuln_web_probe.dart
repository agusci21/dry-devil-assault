import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_web_page.dart';

/// Descubre páginas HTTP/HTTPS en los puertos configurados o abiertos.
///
/// Es un paso interno: no ejecuta software externo. Lee la cabecera `Server`,
/// el código de estado y el `<title>` para reportar servidores web locales
/// (Apache, Tomcat, nginx, etc.) aunque no haya una vulnerabilidad confirmada.
final class VulnWebProbe {
  const VulnWebProbe();

  static const int _maxBodyBytes = 64 * 1024;

  Future<VulnScanResult> probe({
    required VulnTarget target,
    required VulnScanContext context,
    required void Function(String line) onLog,
    bool Function()? isCancelled,
  }) async {
    final ports = context.candidateWebPorts.isEmpty
        ? const [80, 443]
        : context.candidateWebPorts;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..idleTimeout = const Duration(seconds: 4)
      ..userAgent = 'dry_devil/0.1'
      ..badCertificateCallback = (_, _, _) => true;

    final pages = <String, VulnWebPage>{};
    final findings = <VulnFinding>[];

    try {
      onLog('Probando ${ports.length} puerto(s) web…');
      for (final port in ports) {
        if (isCancelled?.call() ?? false) break;
        final schemes = <String>['http', if (context.probeHttps) 'https'];
        for (final scheme in schemes) {
          if (isCancelled?.call() ?? false) break;
          final result = await _probeOne(
            client: client,
            host: target.toNmapText(),
            port: port,
            scheme: scheme,
          );
          if (result == null) continue;
          onLog(
            '[$scheme] ${result.url} · HTTP ${result.statusCode}'
            '${result.server == null ? '' : ' · ${result.server}'}',
          );
          pages.putIfAbsent(result.url, () => result.page);
          findings.add(result.finding);
        }
      }
    } finally {
      client.close(force: true);
    }

    onLog(
      pages.isEmpty
          ? 'No se encontraron páginas web.'
          : 'Páginas web encontradas: ${pages.length}.',
    );

    return VulnScanResult(
      findings: List<VulnFinding>.unmodifiable(findings),
      webPages: List<VulnWebPage>.unmodifiable(pages.values),
    );
  }

  Future<_ProbeHit?> _probeOne({
    required HttpClient client,
    required String host,
    required int port,
    required String scheme,
  }) async {
    final defaultPort =
        (scheme == 'http' && port == 80) || (scheme == 'https' && port == 443);
    final uri = Uri.parse(
      defaultPort ? '$scheme://$host/' : '$scheme://$host:$port/',
    );

    HttpClientResponse response;
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 4));
      request.followRedirects = true;
      request.maxRedirects = 3;
      request.headers.set(HttpHeaders.userAgentHeader, 'dry_devil/0.1');
      response = await request.close().timeout(const Duration(seconds: 4));
    } on Object {
      return null;
    }

    final status = response.statusCode;
    final server = response.headers.value(HttpHeaders.serverHeader);
    final contentType = response.headers.value(HttpHeaders.contentTypeHeader);
    var body = '';
    try {
      final bytes = await response
          .fold<List<int>>(<int>[], (buffer, chunk) {
            if (buffer.length < _maxBodyBytes) buffer.addAll(chunk);
            return buffer;
          })
          .timeout(const Duration(seconds: 4));
      body = utf8.decode(bytes, allowMalformed: true);
    } on Object {
      // Algunos paneles no cierran el cuerpo; el estado y el banner ya sirven.
    }

    final title = _titleOf(body);
    final page = VulnWebPage(
      url: uri.toString(),
      host: host,
      port: port,
      scheme: scheme,
      statusCode: status,
      server: server,
      title: title,
      source: 'web-probe',
    );
    final label = server != null && server.trim().isNotEmpty
        ? server.trim()
        : 'servidor web';
    final finding = VulnFinding(
      host: host,
      port: port,
      protocol: scheme,
      scriptId: 'web-probe',
      title: 'Servidor web: $label',
      severity: VulnSeverity.none,
      details: <String>[
        'URL: ${uri.toString()}',
        'HTTP $status',
        if (title != null && title.isNotEmpty) 'Título: $title',
        if (contentType != null) 'Content-Type: $contentType',
      ].join('\n'),
    );
    return _ProbeHit(
      page: page,
      finding: finding,
      url: uri.toString(),
      statusCode: status,
      server: server,
    );
  }

  String? _titleOf(String html) {
    final match = RegExp(
      r'<title[^>]*>(.*?)</title>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    final raw = match?.group(1);
    if (raw == null) return null;
    final text = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .trim();
    return text.isEmpty ? null : text;
  }
}

final class _ProbeHit {
  const _ProbeHit({
    required this.page,
    required this.finding,
    required this.url,
    required this.statusCode,
    required this.server,
  });

  final VulnWebPage page;
  final VulnFinding finding;
  final String url;
  final int statusCode;
  final String? server;
}
