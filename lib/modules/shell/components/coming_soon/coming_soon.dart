import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';

/// Placeholder shown for a feature that is listed but not yet implemented.
final class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.featureLabel});

  final String featureLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DdSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            DdText(featureLabel, variant: DdTextVariant.heading),
            const SizedBox(height: DdSpacing.md),
            const DdStatusIndicator(
              color: AppColors.warning,
              label: 'Próximamente',
            ),
            const SizedBox(height: DdSpacing.md),
            DdText(
              'Este módulo aún no está implementado.',
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
