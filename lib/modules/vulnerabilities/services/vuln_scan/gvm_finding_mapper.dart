import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';

/// Traduce los hallazgos del reporte del bridge OpenVAS a [VulnFinding].
///
/// Es puro: no accede a red, procesos ni archivos. Deduplica por
/// [VulnFinding.key] y ordena de mayor a menor severidad, luego por host,
/// puerto y título para que la UI sea estable.
final class GvmFindingMapper {
  const GvmFindingMapper();

  /// Tope de caracteres del detalle combinado (descripción + solución) para no
  /// acumular textos enormes en la Pi.
  static const int maxDetailsLength = 2000;

  List<VulnFinding> mapGvmFindings(List<GvmReportFinding> findings) {
    final byKey = <String, VulnFinding>{};
    for (final finding in findings) {
      final mapped = VulnFinding(
        host: finding.host,
        port: finding.port,
        protocol: finding.protocol,
        scriptId: _scriptId(finding.nvtOid),
        title: finding.title,
        severity: _severity(finding.severity),
        cves: finding.cves,
        details: _details(finding),
      );
      byKey.putIfAbsent(mapped.key, () => mapped);
    }

    final mappedFindings = byKey.values.toList()
      ..sort((a, b) {
        final bySeverity = a.severity.rank.compareTo(b.severity.rank);
        if (bySeverity != 0) return bySeverity;
        final byHost = a.host.compareTo(b.host);
        if (byHost != 0) return byHost;
        final byPort = (a.port ?? -1).compareTo(b.port ?? -1);
        if (byPort != 0) return byPort;
        return a.title.compareTo(b.title);
      });
    return List<VulnFinding>.unmodifiable(mappedFindings);
  }

  String _scriptId(String nvtOid) {
    final trimmed = nvtOid.trim();
    return trimmed.isEmpty ? 'openvas' : trimmed;
  }

  VulnSeverity _severity(double severity) {
    if (severity >= 9) return VulnSeverity.critical;
    if (severity >= 7) return VulnSeverity.high;
    if (severity >= 4) return VulnSeverity.medium;
    if (severity > 0) return VulnSeverity.low;
    return VulnSeverity.none;
  }

  String _details(GvmReportFinding finding) {
    final buffer = StringBuffer();
    final description = finding.details;
    if (description != null) buffer.write(description);

    final solution = finding.solution;
    if (solution != null) {
      buffer
        ..write('\n\n')
        ..write('Solución: ')
        ..write(solution);
    }

    final text = buffer.toString();
    if (text.length <= maxDetailsLength) return text;
    return '${text.substring(0, maxDetailsLength - 1)}…';
  }
}
