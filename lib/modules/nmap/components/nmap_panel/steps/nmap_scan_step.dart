import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_choice_list.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_number_stepper.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_toggle_button.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Step 2: technique and ports, with host-discovery options hidden in the
/// collapsed advanced panel.
final class NmapScanStep extends StatelessWidget {
  const NmapScanStep({
    super.key,
    required this.config,
    required this.onChanged,
  });

  final NmapScanConfig config;
  final ValueChanged<NmapScanConfig> onChanged;

  static const _simpleTechniques = [
    NmapTechnique.defaultScan,
    NmapTechnique.tcpSyn,
    NmapTechnique.tcpConnect,
    NmapTechnique.udp,
    NmapTechnique.tcpSynUdp,
    NmapTechnique.pingSweep,
  ];

  static const _advancedTechniques = [
    NmapTechnique.tcpFin,
    NmapTechnique.tcpNull,
    NmapTechnique.tcpXmas,
    NmapTechnique.tcpAck,
    NmapTechnique.tcpWindow,
    NmapTechnique.tcpMaimon,
    NmapTechnique.tcpConnectUdp,
    NmapTechnique.sctpInit,
    NmapTechnique.sctpCookie,
    NmapTechnique.ipProtocol,
    NmapTechnique.listScan,
  ];

  @override
  Widget build(BuildContext context) {
    const portPresets = [
      NmapPortPreset.defaultPorts,
      NmapPortPreset.fast,
      NmapPortPreset.all,
      NmapPortPreset.topPorts,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdExpansionPanel(
          title: 'Técnica de escaneo',
          subtitle: config.technique.label,
          icon: Icons.radar,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NmapChoiceList<NmapTechnique>(
                value: config.technique,
                choices: [
                  for (final technique in _simpleTechniques)
                    NmapChoice(value: technique, label: technique.label),
                ],
                onChanged: (technique) =>
                    onChanged(config.copyWith(technique: technique)),
              ),
              DdText(
                config.technique.description,
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Puertos',
          subtitle: config.portPreset.label,
          icon: Icons.settings_ethernet,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NmapChoiceList<NmapPortPreset>(
                value: config.portPreset,
                choices: [
                  for (final preset in portPresets)
                    NmapChoice(value: preset, label: preset.label),
                ],
                onChanged: (preset) =>
                    onChanged(config.copyWith(portPreset: preset)),
              ),
              if (config.portPreset == NmapPortPreset.topPorts) ...[
                const SizedBox(height: DdSpacing.xs),
                NmapNumberStepper(
                  id: 'top-ports',
                  label: 'Cantidad top',
                  value: config.topPorts,
                  min: 1,
                  max: 65535,
                  step: 100,
                  nullable: false,
                  fallback: 100,
                  onChanged: (value) =>
                      onChanged(config.copyWith(topPorts: value)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Opciones avanzadas',
          subtitle: 'Técnicas, descubrimiento y orden',
          icon: Icons.tune,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdText(
                'Técnicas avanzadas',
                variant: DdTextVariant.label,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              NmapChoiceList<NmapTechnique>(
                value: config.technique,
                choices: [
                  for (final technique in _advancedTechniques)
                    NmapChoice(value: technique, label: technique.label),
                ],
                onChanged: (technique) =>
                    onChanged(config.copyWith(technique: technique)),
              ),
              const SizedBox(height: DdSpacing.md),
              DdText(
                'Descubrimiento de hosts',
                variant: DdTextVariant.label,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              for (final flag in NmapDiscoveryFlag.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: DdSpacing.sm),
                  child: NmapToggleButton(
                    label: flag.label,
                    selected: config.discoveryFlags.contains(flag),
                    onPressed: () => _toggleDiscovery(flag),
                  ),
                ),
              const SizedBox(height: DdSpacing.xs),
              NmapToggleButton(
                label: 'Escaneo secuencial (-r)',
                selected: config.sequential,
                onPressed: () =>
                    onChanged(config.copyWith(sequential: !config.sequential)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _toggleDiscovery(NmapDiscoveryFlag flag) {
    final next = {...config.discoveryFlags};
    if (!next.add(flag)) next.remove(flag);
    onChanged(config.copyWith(discoveryFlags: next));
  }
}
