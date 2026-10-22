import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Compact circular counter used for live capture metrics.
///
/// The circle keeps the number readable while the label sits underneath, so
/// four dials fit on the 480x320 LCD without horizontal scrolling.
final class DdMetricDial extends StatelessWidget {
  const DdMetricDial({
    super.key,
    required this.value,
    required this.label,
    this.color = AppColors.primary,
    this.icon,
  });

  final int value;
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final size = compact ? 42.0 : 52.0;
    return Semantics(
      label: '$label: $value',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 2),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (icon != null)
                  Positioned(
                    top: 4,
                    child: Icon(icon, size: 10, color: color),
                  ),
                DdText(
                  '$value',
                  variant: compact ? DdTextVariant.label : DdTextVariant.body,
                  color: color,
                  maxLines: 1,
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          DdText(
            label,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
