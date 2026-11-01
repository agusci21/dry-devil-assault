import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Fila de selección booleana táctil.
///
/// Mantiene el mínimo táctil de [AppConstants.minTouchTarget] y no depende de
/// `CheckboxListTile`, que no respeta el design system. Con [onChanged] nulo
/// queda deshabilitada y no responde a toques.
final class DdCheckbox extends StatelessWidget {
  const DdCheckbox({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.onChanged,
  });

  final String label;
  final String? subtitle;
  final bool value;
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
                Icon(
                  value ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 24,
                  color: enabled
                      ? value
                            ? AppColors.primary
                            : AppColors.textSecondary
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: DdSpacing.xs),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
