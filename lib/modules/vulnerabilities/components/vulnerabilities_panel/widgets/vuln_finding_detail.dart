import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';

/// Color semántico de la severidad, compartido por listas y detalles.
Color vulnSeverityColor(VulnSeverity severity) {
  return switch (severity) {
    VulnSeverity.critical || VulnSeverity.high => AppColors.danger,
    VulnSeverity.medium => AppColors.warning,
    VulnSeverity.low => AppColors.info,
    VulnSeverity.none || VulnSeverity.unknown => AppColors.textSecondary,
  };
}

/// Hallazgo plegable con severidad, CVEs, evidencia y acción de selección.
final class VulnFindingDetail extends StatelessWidget {
  const VulnFindingDetail({
    super.key,
    required this.finding,
    required this.onSelected,
    this.selected = false,
    this.initiallyExpanded = false,
  });

  final VulnFinding finding;
  final ValueChanged<VulnFinding> onSelected;

  /// `true` cuando este hallazgo es el elegido para el paso de ejecución.
  final bool selected;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final cves = finding.cves.isEmpty
        ? 'Sin CVE asociado'
        : finding.cves.join(', ');
    final evidence = finding.details.trim().isEmpty
        ? 'Sin evidencia adicional.'
        : finding.details;

    return DdExpansionPanel(
      title:
          '${selected ? 'Seleccionado · ' : ''}'
          '${finding.severity.label} · ${finding.title}',
      subtitle: _subtitle(finding),
      titleColor: selected
          ? AppColors.info
          : vulnSeverityColor(finding.severity),
      icon: selected ? Icons.check_circle : Icons.bug_report_outlined,
      initiallyExpanded: initiallyExpanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(finding.title, variant: DdTextVariant.body),
          const SizedBox(height: DdSpacing.sm),
          DdText(
            'Script: ${finding.scriptId}',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            'CVE: $cves',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdText(
            'Evidencia',
            variant: DdTextVariant.label,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(evidence, variant: DdTextVariant.mono),
          const SizedBox(height: DdSpacing.md),
          DdButton(
            label: selected ? 'Hallazgo seleccionado' : 'Usar este hallazgo',
            icon: selected ? Icons.check_circle : Icons.radio_button_unchecked,
            selected: selected,
            onPressed: () => onSelected(finding),
          ),
          if (selected) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Usá › en el encabezado para pasar a ejecución.',
              variant: DdTextVariant.caption,
              color: AppColors.info,
            ),
          ],
        ],
      ),
    );
  }

  String _subtitle(VulnFinding finding) {
    final port = finding.port;
    final parts = <String>[
      if (port != null)
        'puerto $port${finding.protocol == null ? '' : '/${finding.protocol}'}',
      finding.scriptId,
    ];
    return parts.join(' · ');
  }
}
