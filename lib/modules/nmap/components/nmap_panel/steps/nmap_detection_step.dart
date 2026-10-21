import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_choice_list.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_multi_choice.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_number_stepper.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_toggle_button.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Step 3: common detection toggles first, probes and NSE hidden in advanced.
final class NmapDetectionStep extends StatelessWidget {
  const NmapDetectionStep({
    super.key,
    required this.config,
    required this.onChanged,
  });

  final NmapScanConfig config;
  final ValueChanged<NmapScanConfig> onChanged;

  static const _simpleFlags = [
    NmapDetectionFlag.serviceVersion,
    NmapDetectionFlag.osDetection,
    NmapDetectionFlag.aggressive,
    NmapDetectionFlag.openOnly,
  ];

  @override
  Widget build(BuildContext context) {
    final advancedFlags = NmapDetectionFlag.values
        .where((flag) => !_simpleFlags.contains(flag))
        .toList();
    final scriptCount = config.scriptCategories.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdExpansionPanel(
          title: 'Detección',
          subtitle: 'Versiones, SO y salida',
          icon: Icons.manage_search,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final flag in _simpleFlags)
                Padding(
                  padding: const EdgeInsets.only(bottom: DdSpacing.sm),
                  child: NmapToggleButton(
                    label: flag.label,
                    selected: config.detectionFlags.contains(flag),
                    onPressed: () => _toggleDetection(flag),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Opciones avanzadas',
          subtitle: scriptCount == 0 ? 'Sondas y NSE' : '$scriptCount scripts',
          icon: Icons.tune,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final flag in advancedFlags)
                Padding(
                  padding: const EdgeInsets.only(bottom: DdSpacing.sm),
                  child: NmapToggleButton(
                    label: flag.label,
                    selected: config.detectionFlags.contains(flag),
                    onPressed: () => _toggleDetection(flag),
                  ),
                ),
              const SizedBox(height: DdSpacing.xs),
              NmapNumberStepper(
                id: 'version-intensity',
                label: 'Intensidad de versión',
                value: config.versionIntensity,
                min: 0,
                max: 9,
                nullable: false,
                fallback: 7,
                onChanged: (value) =>
                    onChanged(config.copyWith(versionIntensity: value)),
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapNumberStepper(
                id: 'max-os-tries',
                label: 'Intentos de SO',
                value: config.maxOsTries,
                min: 1,
                max: 100,
                onChanged: (value) =>
                    onChanged(config.copyWith(maxOsTries: value)),
              ),
              const SizedBox(height: DdSpacing.md),
              DdText(
                'Categorías NSE',
                variant: DdTextVariant.label,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapMultiChoice<NmapScriptCategory>(
                values: config.scriptCategories,
                choices: [
                  for (final category in NmapScriptCategory.values)
                    NmapChoice(value: category, label: category.label),
                ],
                onToggle: (category, selected) {
                  final next = {...config.scriptCategories};
                  if (selected) {
                    next.add(category);
                  } else {
                    next.remove(category);
                  }
                  onChanged(config.copyWith(scriptCategories: next));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _toggleDetection(NmapDetectionFlag flag) {
    final next = {...config.detectionFlags};
    if (!next.add(flag)) next.remove(flag);
    onChanged(config.copyWith(detectionFlags: next));
  }
}
