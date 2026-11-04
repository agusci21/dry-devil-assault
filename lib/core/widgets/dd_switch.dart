import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Fila táctil de conmutación booleana.
///
/// Mantiene el mínimo táctil de [AppConstants.minTouchTarget] y no depende de
/// `SwitchListTile`, que no respeta el design system. Con [onChanged] nulo
/// queda deshabilitada visual y funcionalmente.
final class DdSwitch extends StatelessWidget {
  const DdSwitch({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.onChanged,
  });

  final String label;
  final bool value;
  final String? subtitle;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;

    return Semantics(
      button: true,
      checked: value,
      enabled: enabled,
      label: subtitle == null ? label : '$label, $subtitle',
      child: Material(
        color: value ? AppColors.surfaceAlt : AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? () => onChanged!(!value) : null,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppConstants.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: DdSpacing.xs,
              vertical: DdSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DdText(
                        label,
                        variant: DdTextVariant.body,
                        color: enabled
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null)
                        DdText(
                          subtitle!,
                          variant: DdTextVariant.caption,
                          color: AppColors.textSecondary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: DdSpacing.xs),
                ExcludeSemantics(
                  child: Switch(
                    value: value,
                    onChanged: enabled ? (_) => onChanged!(!value) : null,
                    activeThumbColor: enabled
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    activeTrackColor: AppColors.primary.withValues(
                      alpha: enabled ? 0.35 : 0.12,
                    ),
                    inactiveThumbColor: enabled
                        ? AppColors.textSecondary
                        : AppColors.textSecondary.withValues(alpha: 0.5),
                    inactiveTrackColor: AppColors.border.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
