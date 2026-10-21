import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Label/value row used to display structured information (system stats, …).
final class DdInfoRow extends StatelessWidget {
  const DdInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final valueVariant = mono ? DdTextVariant.mono : DdTextVariant.body;

    if (DdLayout.isCompact(context)) {
      // On the 480x320 LCD a fixed label column wastes too much width. The
      // label and value flow inline and only wrap when the value does not fit.
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: DdSpacing.xs / 2),
        child: Wrap(
          spacing: DdSpacing.xs,
          runSpacing: 0,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            DdText(
              '$label:',
              variant: DdTextVariant.label,
              color: AppColors.textSecondary,
            ),
            DdText(value, variant: valueVariant),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DdSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: DdText(
              label,
              variant: DdTextVariant.label,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: DdSpacing.sm + 4),
          Expanded(child: DdText(value, variant: valueVariant)),
        ],
      ),
    );
  }
}
