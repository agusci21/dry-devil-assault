import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_command_spec.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_output_parser.dart';

void main() {
  const parser = VulnOutputParser(nmapParser: NmapReportParser());

  test('Naabu extrae y ordena puertos', () {
    final result = parser.parse(
      VulnReportFormat.naabuJsonl,
      '{"host":"192.168.1.10","port":8082}\n'
      '{"host":"192.168.1.10","port":2122}\n',
    );
    expect(result.openPorts, [2122, 8082]);
  });

  test('Nuclei mapea severidad, CVE y URL', () {
    final result = parser.parse(
      VulnReportFormat.nucleiJsonl,
      '{"template-id":"CVE-2011-2523","info":{"name":"vsftpd backdoor",'
      '"severity":"critical","classification":{"cve-id":["CVE-2011-2523"]},'
      '"description":"backdoor"},"host":"http://192.168.1.10:8082",'
      '"matched-at":"http://192.168.1.10:8082/","port":"8082"}\n',
      hostHint: '192.168.1.10',
    );
    expect(result.findings, hasLength(1));
    expect(result.findings.first.severity, VulnSeverity.critical);
    expect(result.findings.first.cves, contains('CVE-2011-2523'));
    expect(result.webPages, hasLength(1));
    expect(result.webPages.first.url, 'http://192.168.1.10:8082/');
  });

  test('Nikto mapea banner, hallazgo y página', () {
    final result = parser.parse(
      VulnReportFormat.niktoJson,
      '{"host":"192.168.1.10","port":8082,"banner":"Apache/2.2.8",'
      '"items":[{"id":"999957","msg":"The anti-clickjacking X-Frame-Options '
      'header is not present.","uri":"/","references":""}]}',
      hostHint: '192.168.1.10',
    );
    expect(result.findings, hasLength(1));
    expect(result.findings.first.scriptId, 'nikto:999957');
    expect(result.webPages, hasLength(1));
    expect(result.webPages.first.server, 'Apache/2.2.8');
  });

  test('Wapiti mapea vulnerabilidades y petición', () {
    final result = parser.parse(
      VulnReportFormat.wapitiJson,
      '{"vulnerabilities":{"SQL Injection":[{"level":3,"module":"sql",'
      '"info":"SQL injection in id","parameter":"id","method":"GET",'
      '"curl":"http://192.168.1.10:8082/?id=1"}]},"infos":{}}',
      hostHint: '192.168.1.10',
    );
    expect(result.findings, hasLength(1));
    expect(result.findings.first.severity, VulnSeverity.high);
    expect(result.findings.first.title, 'Wapiti: SQL Injection · id');
    expect(result.webPages, hasLength(1));
  });
}
