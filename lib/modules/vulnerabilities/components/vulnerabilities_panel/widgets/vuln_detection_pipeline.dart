import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_log_view.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_detection_step.dart';

/// Pasos del plan con su estado y la consola del paso activo.
///
/// Se muestra durante y después de la corrida. Tocar un paso cambia la consola.
final class VulnDetectionPipeline extends StatelessWidget {
  const VulnDetectionPipeline({
    super.key,
    required this.steps,
    required this.activeIndex,
    required this.onSelected,
  });

  final List<VulnDetectionStep> steps;
  final int activeIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return const SizedBox.shrink();
    final index = activeIndex.clamp(0, steps.length - 1);
    final active = steps[index];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DdText(
          'Plan de ejecución',
          variant: DdTextVariant.heading,
          color: AppColors.textPrimary,
        ),
        const SizedBox(height: DdSpacing.xs),
        for (var i = 0; i < steps.length; i++) ...[
          _StepRow(
            index: i,
            step: steps[i],
            active: i == index,
            onTap: () => onSelected(i),
          ),
          if (i != steps.length - 1) const SizedBox(height: DdSpacing.xs),
        ],
        const SizedBox(height: DdSpacing.sm),
        if (active.summary != null && active.summary!.trim().isNotEmpty) ...[
          DdText(
            active.summary!,
            variant: DdTextVariant.caption,
            color: _statusColor(active.status),
          ),
          const SizedBox(height: DdSpacing.xs),
        ],
        VulnLogView(lines: active.logs, initiallyExpanded: false),
      ],
    );
  }

  static Color _statusColor(VulnStepStatus status) {
    return switch (status) {
      VulnStepStatus.pending => AppColors.textSecondary,
      VulnStepStatus.running => AppColors.primary,
      VulnStepStatus.completed => AppColors.success,
      VulnStepStatus.failed => AppColors.danger,
      VulnStepStatus.skipped => AppColors.warning,
      VulnStepStatus.notInstalled => AppColors.warning,
    };
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.step,
    required this.active,
    required this.onTap,
  });

  final int index;
  final VulnDetectionStep step;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = VulnDetectionPipeline._statusColor(step.status);
    final detail = step.summary?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdButton(
          label: '${index + 1}. ${step.tool.label}',
          icon: _icon(step.status),
          selected: active,
          dense: true,
          onPressed: onTap,
        ),
        const SizedBox(height: 2),
        DdText(
          detail == null || detail.isEmpty
              ? step.status.label
              : '${step.status.label} · $detail',
          variant: DdTextVariant.caption,
          color: color,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  IconData _icon(VulnStepStatus status) {
    return switch (status) {
      VulnStepStatus.pending => Icons.radio_button_unchecked,
      VulnStepStatus.running => Icons.hourglass_top,
      VulnStepStatus.completed => Icons.check_circle_outline,
      VulnStepStatus.failed => Icons.error_outline,
      VulnStepStatus.skipped => Icons.skip_next,
      VulnStepStatus.notInstalled => Icons.download_outlined,
    };
  }
}
