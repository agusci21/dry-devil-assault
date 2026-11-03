import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_finding_detail.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';

/// Hallazgos agrupados por host, con un máximo de [maxVisible] entradas.
///
/// Cada host se pliega en un [DdExpansionPanel] y cada hallazgo, dentro, en otro
/// panel con severidad, CVEs y evidencia. Seleccionar un hallazgo no cambia de
/// paso: solo lo marca para el paso de ejecución.
final class VulnFindingList extends StatelessWidget {
  const VulnFindingList({
    super.key,
    required this.groups,
    required this.onSelected,
    this.selectedFinding,
    this.maxVisible = 200,
  });

  final Map<String, List<VulnFinding>> groups;
  final ValueChanged<VulnFinding> onSelected;

  /// Hallazgo resaltado actualmente, si lo hay.
  final VulnFinding? selectedFinding;
  final int maxVisible;

  @override
  Widget build(BuildContext context) {
    final total = groups.values.fold<int>(0, (sum, list) => sum + list.length);
    if (total == 0) {
      return const DdPanel(
        child: DdText(
          'Todavía no hay hallazgos para mostrar.',
          variant: DdTextVariant.body,
          color: AppColors.textSecondary,
        ),
      );
    }

    var budget = maxVisible;
    final visible = <String, List<VulnFinding>>{};
    for (final entry in groups.entries) {
      if (budget <= 0) break;
      final take = entry.value.take(budget).toList(growable: false);
      if (take.isEmpty) continue;
      visible[entry.key] = take;
      budget -= take.length;
    }
    final shown = maxVisible - budget;
    final hosts = visible.entries.toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(
          shown < total
              ? 'Mostrando $shown de $total hallazgos.'
              : '$total hallazgos en ${groups.length} hosts.',
          variant: DdTextVariant.caption,
          color: shown < total ? AppColors.warning : AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        for (var index = 0; index < hosts.length; index++) ...[
          _HostGroup(
            host: hosts[index].key,
            findings: hosts[index].value,
            onSelected: onSelected,
            selectedFinding: selectedFinding,
          ),
          if (index != hosts.length - 1) const SizedBox(height: DdSpacing.sm),
        ],
      ],
    );
  }
}

class _HostGroup extends StatelessWidget {
  const _HostGroup({
    required this.host,
    required this.findings,
    required this.onSelected,
    required this.selectedFinding,
  });

  final String host;
  final List<VulnFinding> findings;
  final ValueChanged<VulnFinding> onSelected;
  final VulnFinding? selectedFinding;

  @override
  Widget build(BuildContext context) {
    final worst = _worstSeverity(findings);
    final count = findings.length;

    return DdExpansionPanel(
      title: host,
      subtitle: '$count hallazgos · ${worst.label}',
      titleColor: vulnSeverityColor(worst),
      icon: Icons.dns_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < findings.length; index++) ...[
            VulnFindingDetail(
              finding: findings[index],
              onSelected: onSelected,
              selected: selectedFinding == findings[index],
            ),
            if (index != findings.length - 1)
              const SizedBox(height: DdSpacing.sm),
          ],
        ],
      ),
    );
  }

  VulnSeverity _worstSeverity(List<VulnFinding> findings) {
    var worst = findings.first.severity;
    for (final finding in findings) {
      if (finding.severity.rank < worst.rank) worst = finding.severity;
    }
    return worst;
  }
}
