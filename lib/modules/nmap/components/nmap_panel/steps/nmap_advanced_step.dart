import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_choice_list.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_multi_choice.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_number_stepper.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_toggle_button.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Step 4: timing first, the app-level inactivity watchdog always visible,
/// every niche nmap option inside a collapsed advanced panel.
final class NmapAdvancedStep extends StatelessWidget {
  const NmapAdvancedStep({
    super.key,
    required this.config,
    required this.onChanged,
  });

  final NmapScanConfig config;
  final ValueChanged<NmapScanConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdExpansionPanel(
          title: 'Timing',
          subtitle: config.timing.label,
          icon: Icons.speed,
          initiallyExpanded: true,
          child: NmapChoiceList<NmapTiming>(
            value: config.timing,
            choices: [
              for (final timing in NmapTiming.values)
                NmapChoice(value: timing, label: timing.label),
            ],
            onChanged: (timing) => onChanged(config.copyWith(timing: timing)),
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        NmapNumberStepper(
          id: 'session-timeout',
          label: 'Sin actividad (min)',
          value: '${config.inactivityTimeout.inMinutes}',
          min: 0,
          max: 10,
          step: 1,
          nullable: false,
          fallback: 2,
          onChanged: (value) {
            final minutes = int.tryParse(value);
            if (minutes == null) return;
            onChanged(
              config.copyWith(
                inactivityTimeout: Duration(minutes: minutes),
              ),
            );
          },
        ),
        const SizedBox(height: DdSpacing.xs),
        const DdText(
          'Aborta si nmap no emite salida durante este tiempo '
          '(no es un flag de nmap). 0 = deshabilitado.',
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Opciones avanzadas',
          subtitle: 'Rendimiento, envío y evasión',
          icon: Icons.tune,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NmapNumberStepper(
                id: 'max-rate',
                label: 'Tasa máxima',
                value: config.maxRate,
                min: 100,
                max: 1000000000,
                step: 100,
                onChanged: (value) =>
                    onChanged(config.copyWith(maxRate: value)),
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapNumberStepper(
                id: 'max-retries',
                label: 'Reintentos máx.',
                value: config.maxRetries,
                min: 0,
                max: 10,
                onChanged: (value) =>
                    onChanged(config.copyWith(maxRetries: value)),
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapNumberStepper(
                id: 'mtu',
                label: 'MTU (múltiplo de 8)',
                value: config.mtu,
                min: 8,
                max: 1500,
                step: 8,
                onChanged: (value) => onChanged(config.copyWith(mtu: value)),
              ),
              const SizedBox(height: DdSpacing.md),
              DdText(
                'Modo de envío',
                variant: DdTextVariant.label,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapChoiceList<NmapSendMode>(
                value: config.sendMode,
                choices: [
                  for (final mode in NmapSendMode.values)
                    NmapChoice(value: mode, label: mode.label),
                ],
                onChanged: (mode) => onChanged(config.copyWith(sendMode: mode)),
              ),
              const SizedBox(height: DdSpacing.md),
              DdText(
                'Nivel de salida',
                variant: DdTextVariant.label,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapChoiceList<NmapVerbosity>(
                value: config.verbosity,
                choices: [
                  for (final verbosity in NmapVerbosity.values)
                    NmapChoice(value: verbosity, label: verbosity.label),
                ],
                onChanged: (verbosity) =>
                    onChanged(config.copyWith(verbosity: verbosity)),
              ),
              const SizedBox(height: DdSpacing.md),
              DdText(
                'Evasión y paquetes',
                variant: DdTextVariant.label,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              for (final flag in NmapAdvancedFlag.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: DdSpacing.sm),
                  child: NmapToggleButton(
                    label: flag.label,
                    selected: config.advancedFlags.contains(flag),
                    onPressed: () => _toggleAdvanced(flag),
                  ),
                ),
              const SizedBox(height: DdSpacing.md),
              DdText(
                'Flags TCP (--scanflags)',
                variant: DdTextVariant.label,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapMultiChoice<NmapTcpFlag>(
                values: config.scanFlags,
                choices: [
                  for (final flag in NmapTcpFlag.values)
                    NmapChoice(value: flag, label: flag.token),
                ],
                onToggle: (flag, selected) {
                  final next = {...config.scanFlags};
                  if (selected) {
                    next.add(flag);
                  } else {
                    next.remove(flag);
                  }
                  onChanged(config.copyWith(scanFlags: next));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _toggleAdvanced(NmapAdvancedFlag flag) {
    final next = {...config.advancedFlags};
    if (!next.add(flag)) next.remove(flag);
    onChanged(config.copyWith(advancedFlags: next));
  }
}
