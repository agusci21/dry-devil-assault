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
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected;
  final bool dense;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final height = dense
        ? (compact ? 40.0 : AppConstants.minTouchTarget)
        : (compact
              ? AppConstants.minTouchTarget
              : AppConstants.largeControlSize);
    final iconSize = compact ? 20.0 : 24.0;
    final horizontalPadding = compact ? DdSpacing.sm : DdSpacing.md;
    final enabled = onPressed != null;
    final background = selected
        ? AppColors.primary
        : danger
        ? AppColors.danger
        : enabled
        ? AppColors.surfaceAlt
        : AppColors.surfaceAlt.withValues(alpha: 0.4);
    final foreground = selected
        ? AppColors.onPrimary
        : danger
        ? AppColors.onDanger
        : AppColors.textPrimary;

    return SizedBox(
      height: height,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: foreground, size: iconSize),
                  const SizedBox(width: DdSpacing.sm),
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
