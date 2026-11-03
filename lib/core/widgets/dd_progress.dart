import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Centered loading indicator with an optional caption.
final class DdProgress extends StatelessWidget {
  const DdProgress({super.key, this.label, this.value});

  final String? label;

  /// Progreso entre 0 y 1. `null` deja el indicador indeterminado.
  final double? value;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: AppColors.primary, value: value),
          if (label != null) ...[
            const SizedBox(height: DdSpacing.md),
            DdText(
              label!,
              variant: DdTextVariant.label,
              color: AppColors.textSecondary,
            ),
          ],
        ],
      ),
    );
  }
}
