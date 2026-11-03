import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_web_page.dart';

/// Resultado agregado de un paso o de una corrida completa.
final class VulnScanResult extends Equatable {
  const VulnScanResult({
    this.findings = const [],
    this.webPages = const [],
    this.openPorts = const [],
  });

  static const VulnScanResult empty = VulnScanResult();

  final List<VulnFinding> findings;
  final List<VulnWebPage> webPages;

  /// Puertos abiertos descubiertos por Naabu o Nmap.
  final List<int> openPorts;

  bool get isEmpty => findings.isEmpty && webPages.isEmpty && openPorts.isEmpty;

  /// Combina dos resultados deduplicando por clave y ordenando por severidad.
  VulnScanResult merge(VulnScanResult other) {
    final findingsByKey = <String, VulnFinding>{
      for (final finding in findings) finding.key: finding,
    };
    for (final finding in other.findings) {
      findingsByKey.putIfAbsent(finding.key, () => finding);
    }
    final mergedFindings = findingsByKey.values.toList()
      ..sort((a, b) {
        final bySeverity = a.severity.rank.compareTo(b.severity.rank);
        if (bySeverity != 0) return bySeverity;
        final byHost = a.host.compareTo(b.host);
        if (byHost != 0) return byHost;
        final byPort = (a.port ?? -1).compareTo(b.port ?? -1);
        if (byPort != 0) return byPort;
        return a.title.compareTo(b.title);
      });

    final pagesByUrl = <String, VulnWebPage>{
      for (final page in webPages) page.url: page,
    };
    for (final page in other.webPages) {
      pagesByUrl.putIfAbsent(page.url, () => page);
    }
    final mergedPages = pagesByUrl.values.toList()
      ..sort((a, b) => a.url.compareTo(b.url));

    final ports = <int>{...openPorts, ...other.openPorts}.toList()..sort();

    return VulnScanResult(
      findings: List<VulnFinding>.unmodifiable(mergedFindings),
      webPages: List<VulnWebPage>.unmodifiable(mergedPages),
      openPorts: List<int>.unmodifiable(ports),
    );
  }

  @override
  List<Object?> get props => [findings, webPages, openPorts];
}
