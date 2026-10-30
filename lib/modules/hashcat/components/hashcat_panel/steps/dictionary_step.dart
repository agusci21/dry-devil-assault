import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// Step 3: dictionary selection.
final class DictionaryStep extends StatelessWidget {
  const DictionaryStep({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    final candidates = state.ssidCandidates.length;

    return DdPanel(
      title: 'Diccionario',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Elegí el diccionario o usá los candidatos del SSID.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          _ssidCard(candidates),
          if (state.useSsidDictionary && candidates == 0) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(
              message:
                  'No se generaron candidatos del SSID. Elegí un diccionario '
                  'o revisá el nombre de la red.',
            ),
          ],
          const SizedBox(height: DdSpacing.sm),
          DdText(
            'Diccionarios disponibles',
            variant: DdTextVariant.label,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.xs),
          if (state.wordlistsLoading)
            DdText(
              'Buscando diccionarios…',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          if (state.wordlistsError != null)
            DdAlert(message: state.wordlistsError!.message),
          if (!state.wordlistsLoading && state.wordlists.isEmpty)
            const DdAlert(
              message:
                  'No hay diccionarios. Instalá wordlists en '
                  '/usr/share/wordlists o usá el diccionario del SSID.',
            )
          else
            for (var index = 0; index < state.wordlists.length; index++) ...[
              if (index > 0) const SizedBox(height: DdSpacing.sm),
              _wordlistCard(state.wordlists[index], index),
            ],
        ],
      ),
    );
  }

  Widget _ssidCard(int candidates) {
    return HashcatOptionCard(
      key: const ValueKey<String>('ssid-dictionary'),
      selected: state.useSsidDictionary,
      onTap: () => cubit.setUseSsidDictionary(!state.useSsidDictionary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(
            'Diccionario basado en el SSID',
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            'Usa el nombre de la red y variantes (años, sufijos). '
            'Es lo más rápido para WiFi.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          DdText(
            'Candidatos generados: $candidates',
            variant: DdTextVariant.caption,
            color: candidates > 0 ? AppColors.primary : AppColors.warning,
          ),
        ],
      ),
    );
  }

  Widget _wordlistCard(HashcatWordlist wordlist, int index) {
    final selected =
        !state.useSsidDictionary && index == state.selectedWordlistIndex;

    return HashcatOptionCard(
      key: ValueKey<String>('wordlist-$index'),
      selected: selected,
      onTap: () => cubit.selectWordlist(index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(
            wordlist.name,
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            'Origen: ${_originLabel(wordlist)}',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          DdText(
            'Tamaño: ${_sizeLabel(wordlist)}',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  static String _originLabel(HashcatWordlist wordlist) {
    return wordlist.source == HashcatWordlistSource.bundled
        ? 'Incluido (recomendado para empezar)'
        : wordlist.source.label;
  }

  static String _sizeLabel(HashcatWordlist wordlist) {
    final bytes = wordlist.sizeBytes;
    if (bytes == null) return 'desconocido';
    return Format.bytes(bytes);
  }
}
