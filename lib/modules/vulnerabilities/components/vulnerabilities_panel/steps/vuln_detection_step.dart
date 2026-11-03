import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_state.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_finding_list.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_target_selector.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_tool_list.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Paso 1: objetivo táctil, herramienta de detección y hallazgos agrupados.
final class VulnDetectionStep extends StatefulWidget {
  const VulnDetectionStep({
    super.key,
    required this.state,
    required this.onToolSelected,
    required this.onTargetChanged,
    required this.onStart,
    required this.onCancel,
    required this.onFindingSelected,
  });

  final VulnerabilitiesState state;
  final ValueChanged<VulnDetectionTool> onToolSelected;
  final ValueChanged<VulnTarget> onTargetChanged;
  final VoidCallback onStart;
  final VoidCallback onCancel;
  final ValueChanged<VulnFinding> onFindingSelected;

  @override
  State<VulnDetectionStep> createState() => _VulnDetectionStepState();
}

class _VulnDetectionStepState extends State<VulnDetectionStep> {
  String? _warning;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final statuses = mergeVulnToolStatuses(
      detected: state.detectionTools,
      expected: {
        for (final tool in VulnDetectionTool.values) tool.name: tool.label,
      },
    );
    final selected = state.selectedDetectionTool;
    final selectedStatus = selected == null
        ? null
        : vulnToolStatusFor(statuses, selected.name);
    final running =
        state.phase == VulnRunPhase.running ||
        state.phase == VulnRunPhase.finishing;
    final progress = state.progress;
    final canScan =
        state.canStartDetection && (selectedStatus?.isAvailable ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.message != null) ...[
          DdAlert(message: state.message!),
          const SizedBox(height: DdSpacing.sm),
        ],
        DdExpansionPanel(
          title: 'Objetivo',
          subtitle: state.target.toNmapText(),
          icon: Icons.my_location,
          initiallyExpanded: true,
          child: VulnTargetSelector(
            target: state.target,
            enabled: !running,
            onChanged: widget.onTargetChanged,
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Herramienta de detección',
          subtitle: selected?.label ?? 'Sin selección',
          icon: Icons.security,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VulnToolList(
                statuses: statuses,
                selectedId: selected?.name,
                onSelected: _selectTool,
                onBlocked: _blockTool,
              ),
              if (_warning != null) ...[
                const SizedBox(height: DdSpacing.sm),
                DdAlert(message: _warning!),
              ],
            ],
          ),
        ),
        if (selectedStatus != null && !selectedStatus.isAvailable) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(
            message:
                '${selectedStatus.label} no se puede ejecutar '
                        '(${selectedStatus.state.label.toLowerCase()}). '
                        '${selectedStatus.detail ?? ''}'
                    .trim(),
          ),
        ],
        const SizedBox(height: DdSpacing.md),
        DdButton(
          key: const ValueKey<String>('vuln-scan-button'),
          label: 'Escanear',
          icon: Icons.play_arrow,
          onPressed: running ? null : (canScan ? widget.onStart : null),
        ),
        if (state.phase == VulnRunPhase.running) ...[
          const SizedBox(height: DdSpacing.sm),
          DdButton(
            key: const ValueKey<String>('vuln-scan-cancel'),
            label: 'Cancelar',
            icon: Icons.stop,
            danger: true,
            onPressed: widget.onCancel,
          ),
        ],
        if (state.phase == VulnRunPhase.running ||
            state.phase == VulnRunPhase.finishing) ...[
          const SizedBox(height: DdSpacing.sm),
          DdProgress(
            value: progress,
            label: state.phase == VulnRunPhase.finishing
                ? 'Procesando hallazgos…'
                : progress == null
                ? 'Detección en curso…'
                : 'Detección en curso · ${(progress * 100).round()}%',
          ),
        ],
        if (state.discoveringExploits) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdProgress(label: 'Buscando módulos compatibles…'),
        ],
        if (state.phase == VulnRunPhase.idle && state.findings.isEmpty) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdPanel(
            child: DdText(
              'Elegí el objetivo y una herramienta disponible; después pulsa '
              'Escanear. Al terminar, seleccioná un hallazgo y usá › en el '
              'encabezado para pasar a ejecución.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        if (!running && state.findings.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.md),
          DdText(
            'Hallazgos',
            variant: DdTextVariant.heading,
            color: AppColors.textPrimary,
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Tocá un hallazgo para seleccionarlo. Usá › en el encabezado para '
            'pasar a ejecución.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          VulnFindingList(
            groups: state.findingsByHost,
            onSelected: widget.onFindingSelected,
            selectedFinding: state.selectedFinding,
          ),
        ],
        if (!running &&
            state.phase == VulnRunPhase.done &&
            state.findings.isEmpty &&
            state.message == null) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdPanel(
            child: DdText(
              'La detección no encontró hallazgos.',
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        if (state.historySaved) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdText(
            'Auditoría guardada en el historial.',
            variant: DdTextVariant.caption,
            color: AppColors.success,
          ),
        ],
      ],
    );
  }

  void _selectTool(VulnToolStatus status) {
    final tool = VulnDetectionTool.values.asNameMap()[status.id];
    if (tool == null) return;
    setState(() => _warning = null);
    widget.onToolSelected(tool);
  }

  void _blockTool(VulnToolStatus status) {
    final detail = status.detail?.trim();
    final suffix = detail == null || detail.isEmpty ? '' : ' $detail';
    setState(() {
      _warning =
          '${status.label} no se puede ejecutar '
          '(${status.state.label.toLowerCase()}).$suffix '
          'Elegí una herramienta disponible.';
    });
  }
}
