import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';

/// Step 1: choose one of the five DoS families.
final class DosFamilyStep extends StatelessWidget {
  const DosFamilyStep({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final DosFamily? selected;
  final ValueChanged<DosFamily> onSelected;

  IconData _iconFor(DosFamily family) {
    return switch (family) {
      DosFamily.transport => Icons.swap_vert,
      DosFamily.application => Icons.language,
      DosFamily.resource => Icons.memory,
      DosFamily.wireless => Icons.wifi,
      DosFamily.amplification => Icons.graphic_eq,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DdText('Familia de la prueba', variant: DdTextVariant.heading),
        const SizedBox(height: DdSpacing.xs),
        const DdText(
          'Cada familia agrupa técnicas con requisitos y riesgo similares.',
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        for (final family in DosFamily.values)
          Padding(
            padding: const EdgeInsets.only(bottom: DdSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DdButton(
                  label: family.label,
                  icon: _iconFor(family),
                  selected: selected == family,
                  onPressed: () => onSelected(family),
                ),
                Padding(
                  padding: const EdgeInsets.only(
                    left: DdSpacing.sm,
                    top: DdSpacing.xs,
                  ),
                  child: DdText(
                    family.summary,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
