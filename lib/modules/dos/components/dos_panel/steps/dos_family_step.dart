import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';

/// Step 1: choose one of the five DoS families.
///
/// [availabilityFor] declares which families have a working backend; the rest
/// stay visible but disabled, with the reason supplied by the catalog.
final class DosFamilyStep extends StatelessWidget {
  const DosFamilyStep({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.availabilityFor,
  });

  final DosFamily? selected;
  final ValueChanged<DosFamily> onSelected;
  final DosTechniqueAvailability Function(DosFamily family) availabilityFor;

  IconData _iconFor(DosFamily family) {
    return switch (family) {
      DosFamily.transport => Icons.swap_vert,
      DosFamily.application => Icons.language,
      DosFamily.resource => Icons.memory,
      DosFamily.wireless => Icons.wifi,
      DosFamily.amplification => Icons.graphic_eq,
    };
  }

  Widget _familyCard(DosFamily family, DosTechniqueAvailability availability) {
    final available = availability.available;

    return Padding(
      padding: const EdgeInsets.only(bottom: DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdButton(
            label: family.label,
            icon: _iconFor(family),
            selected: selected == family,
            onPressed: available ? () => onSelected(family) : null,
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
          if (!available)
            Padding(
              padding: const EdgeInsets.only(
                left: DdSpacing.sm,
                top: DdSpacing.xs,
              ),
              child: DdText(
                availability.reason ?? 'No disponible.',
                variant: DdTextVariant.caption,
                color: AppColors.danger,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DdText(
          'Cada familia agrupa técnicas con requisitos y riesgo similares.',
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        for (final family in DosFamily.values)
          _familyCard(family, availabilityFor(family)),
      ],
    );
  }
}
