import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Large, touch-friendly primary button.
///
/// Fills the width it is given; place it in a width-bounded context
/// (a `Column` with `CrossAxisAlignment.stretch`, a `SizedBox(width:)`, …).
final class DdButton extends StatelessWidget {
  const DdButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.selected = false,
    this.dense = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final height = dense
        ? AppConstants.minTouchTarget
        : AppConstants.largeControlSize;
    final enabled = onPressed != null;
    final background = selected
        ? AppColors.primary
        : enabled
        ? AppColors.surfaceAlt
        : AppColors.surfaceAlt.withValues(alpha: 0.4);
    final foreground = selected ? AppColors.onPrimary : AppColors.textPrimary;

    return SizedBox(
      height: height,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DdSpacing.md),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: foreground, size: 24),
                  const SizedBox(width: DdSpacing.sm + 4),
                ],
                Expanded(
                  child: DdText(
                    label,
                    variant: dense ? DdTextVariant.label : DdTextVariant.body,
                    color: foreground,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
