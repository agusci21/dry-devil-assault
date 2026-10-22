import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';

/// Square icon-only button (used for panel toggles, D-pad arrows, …).
final class DdIconButton extends StatelessWidget {
  const DdIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.size = AppConstants.largeControlSize,
    this.selected = false,
    this.danger = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final bool selected;
  final bool danger;

  @override
  Widget build(BuildContext context) {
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
        : enabled
        ? AppColors.textPrimary
        : AppColors.textSecondary.withValues(alpha: 0.5);

    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Icon(icon, color: foreground, size: size * 0.5),
        ),
      ),
    );
  }
}
