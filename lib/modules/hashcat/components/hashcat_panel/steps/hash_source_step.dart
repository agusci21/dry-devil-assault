import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';

/// Step 1: pick the capture to crack.
final class HashSourceStep extends StatelessWidget {
  const HashSourceStep({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    final sources = state.hashSources;
    final autoStopped = cubit.launchData?.autoStopped ?? false;

    return DdPanel(
      title: 'Origen de hashes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Seleccioná la captura que querés crackear.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          if (autoStopped) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(
              message:
                  'La captura se detuvo automáticamente. '
                  'Se usan los hashes obtenidos hasta ese momento.',
            ),
          ],
          if (sources.isEmpty) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(
              message:
                  'No hay capturas con hashes. Capturá un handshake desde el '
                  'módulo Captura y volvé a este paso.',
            ),
          ] else ...[
            const SizedBox(height: DdSpacing.sm),
            for (var index = 0; index < sources.length; index++) ...[
              if (index > 0) const SizedBox(height: DdSpacing.sm),
              _sourceCard(sources[index], index),
            ],
          ],
        ],
      ),
    );
  }

  Widget _sourceCard(HashcatHashSource source, int index) {
    final available = source.isAvailable;
    final selected = index == state.selectedHashIndex;

    return HashcatOptionCard(
      key: ValueKey<String>('hash-source-$index'),
      selected: selected,
      onTap: available ? () => cubit.selectHashSource(index) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(
            source.ssid?.trim().isNotEmpty == true
                ? source.ssid!
                : '(sin SSID)',
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            'BSSID: ${_bssidOf(source)} · ${source.hashCount} hashes',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            available ? 'Disponible' : 'No disponible: falta el .hc22000',
            variant: DdTextVariant.caption,
            color: available ? AppColors.primary : AppColors.warning,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  static String _bssidOf(HashcatHashSource source) {
    return source.resolvedBssid ?? '\u2014';
  }
}
