import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_technique_card.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';

/// Step 2: pick a technique of [family] from the catalog.
///
/// The catalog also answers availability, so missing binaries, root or monitor
/// interfaces disable the card with a legible reason.
final class DosTechniqueStep extends StatelessWidget {
  const DosTechniqueStep({
    super.key,
    required this.catalog,
    required this.capabilities,
    required this.family,
    required this.selectedTechniqueId,
    required this.onSelected,
  });

  final DosTechniqueCatalog catalog;
  final DosCapabilities? capabilities;
  final DosFamily? family;
  final String? selectedTechniqueId;
  final ValueChanged<DosTechniqueSpec> onSelected;

  @override
  Widget build(BuildContext context) {
    final currentFamily = family;
    if (currentFamily == null) {
      return const DdText(
        'Elige primero una familia de pruebas.',
        variant: DdTextVariant.body,
        color: AppColors.textSecondary,
      );
    }

    final specs = catalog.forFamily(currentFamily);
    final caps = capabilities;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(currentFamily.label, variant: DdTextVariant.heading),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          currentFamily.summary,
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        if (caps == null)
          const DdProgress(label: 'Comprobando capacidades…')
        else ...[
          if (specs.isEmpty)
            const DdText(
              'No hay técnicas registradas para esta familia.',
              variant: DdTextVariant.body,
              color: AppColors.warning,
            ),
          for (final spec in specs)
            Padding(
              padding: const EdgeInsets.only(bottom: DdSpacing.sm),
              child: DosTechniqueCard(
                spec: spec,
                availability: catalog.availability(spec, caps),
                selected: spec.id == selectedTechniqueId,
                onSelected: () => onSelected(spec),
              ),
            ),
        ],
      ],
    );
  }
}
