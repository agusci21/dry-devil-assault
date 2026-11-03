import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';

/// Traduce las vulnerabilidades que Nmap ya interpretó a hallazgos del módulo.
///
/// Es puro: no accede a procesos ni a archivos. Deduplica por
/// [VulnFinding.key] y ordena de mayor a menor severidad (primero las
/// críticas).
final class VulnFindingMapper {
  const VulnFindingMapper();

  List<VulnFinding> map(List<NmapHost> hosts) {
    final byKey = <String, VulnFinding>{};
    for (final host in hosts) {
      for (final vulnerability in host.vulnerabilities) {
        final finding = VulnFinding(
          host: host.address,
          port: vulnerability.port,
          protocol: vulnerability.protocol,
          scriptId: vulnerability.scriptId,
          title: vulnerability.title,
          severity: _severity(vulnerability.severity),
          cves: vulnerability.cves,
          details: vulnerability.details,
        );
        byKey.putIfAbsent(finding.key, () => finding);
      }
    }

    final findings = byKey.values.toList()
      ..sort((a, b) {
        final bySeverity = a.severity.rank.compareTo(b.severity.rank);
        if (bySeverity != 0) return bySeverity;
        final byHost = a.host.compareTo(b.host);
        if (byHost != 0) return byHost;
        final byPort = (a.port ?? -1).compareTo(b.port ?? -1);
        if (byPort != 0) return byPort;
        return a.title.compareTo(b.title);
      });
    return List<VulnFinding>.unmodifiable(findings);
  }

  VulnSeverity _severity(NmapVulnerabilitySeverity severity) {
    return switch (severity) {
      NmapVulnerabilitySeverity.critical => VulnSeverity.critical,
      NmapVulnerabilitySeverity.high => VulnSeverity.high,
      NmapVulnerabilitySeverity.medium => VulnSeverity.medium,
      NmapVulnerabilitySeverity.low => VulnSeverity.low,
      NmapVulnerabilitySeverity.unknown => VulnSeverity.unknown,
    };
  }
}
