import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_risk.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

/// Touch card for one catalog technique.
///
/// Unavailable techniques render a disabled action plus the reason, so the
/// operator understands why a tool cannot run instead of facing a silent gap.
final class DosTechniqueCard extends StatelessWidget {
  const DosTechniqueCard({
    super.key,
    required this.spec,
    required this.availability,
    required this.selected,
    required this.onSelected,
  });

  final DosTechniqueSpec spec;
  final DosTechniqueAvailability availability;
  final bool selected;
  final VoidCallback onSelected;

  Color get _riskColor => switch (spec.risk) {
    DosRisk.low => AppColors.success,
    DosRisk.medium => AppColors.warning,
    DosRisk.high => AppColors.danger,
  };

  @override
  Widget build(BuildContext context) {
    final available = availability.available;
    final compact = DdLayout.isCompact(context);

    return DdPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DdText(
                  spec.label,
                  variant: DdTextVariant.body,
                  color: selected ? AppColors.primary : AppColors.textPrimary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              DdText(
                'Riesgo ${spec.risk.label}',
                variant: DdTextVariant.caption,
                color: _riskColor,
                maxLines: 1,
              ),
              const SizedBox(width: DdSpacing.xs),
              Semantics(
                button: true,
                label: selected
                    ? '${spec.label} seleccionada'
                    : available
                    ? 'Elegir ${spec.label}'
                    : '${spec.label} no disponible',
                child: DdIconButton(
                  icon: selected
                      ? Icons.check_circle_outline
                      : available
                      ? Icons.arrow_forward
                      : Icons.block,
                  size: compact
                      ? AppConstants.minTouchTarget
                      : AppConstants.largeControlSize,
                  selected: selected,
                  onPressed: available ? onSelected : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            spec.summary,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          if (available) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              '${spec.binary} · paquete ${spec.aptPackage}',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (!available) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              availability.reason ?? 'capacidad faltante',
              variant: DdTextVariant.caption,
              color: AppColors.danger,
            ),
          ],
        ],
      ),
    );
  }
}
