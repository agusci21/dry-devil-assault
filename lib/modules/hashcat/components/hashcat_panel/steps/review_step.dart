import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_mode_detector.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// Step 7: review and start.
final class ReviewStep extends StatelessWidget {
  const ReviewStep({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    final hash = state.selectedHash;
    final device = state.selectedDevice;
    final wordlist = state.selectedWordlist;
    final command = state.previewCommand;
    // `startBlockers` ya devuelve mensajes en español: nunca mostramos claves
    // crudas del estado ni errores de infraestructura.
    final blockers = state.startBlockers;

    return DdPanel(
      title: 'Revisar',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Revisá la configuración antes de iniciar.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdInfoRow(
            label: 'Captura',
            value: hash == null ? 'Sin captura' : _captureSummary(hash),
          ),
          DdInfoRow(
            label: 'Perfil',
            value:
                '${state.profile.label} · -w '
                '${state.profile.workloadProfile} · '
                '${state.profile.optimizedKernel ? '-O activado' : '-O desactivado'}',
          ),
          DdInfoRow(label: 'Diccionario', value: _dictionarySummary(wordlist)),
          DdInfoRow(label: 'Reglas', value: _rulesSummary()),
          DdInfoRow(
            label: 'Dispositivo',
            value: device == null
                ? 'Sin dispositivo'
                : '${device.name} · ${device.type.label}',
          ),
          DdInfoRow(label: 'Modo hash', value: _hashModeSummary(hash)),
          DdInfoRow(
            label: 'Auto-pausa',
            value: state.autoPauseEnabled
                ? 'Activada · pausa a ${state.tempThresholdC} °C · '
                      'aviso a 75 °C'
                : 'Desactivada · umbral conservado: ${state.tempThresholdC} °C',
          ),
          DdInfoRow(
            label: 'Forzado',
            value: state.force ? 'Sí (--force)' : 'No',
          ),
          const SizedBox(height: DdSpacing.md),
          DdText(
            'Comando',
            variant: DdTextVariant.label,
            color: AppColors.primary,
          ),
          const SizedBox(height: DdSpacing.xs),
          if (command == null)
            const DdAlert(
              message:
                  'Completá la captura, el diccionario y el dispositivo para '
                  'ver el comando exacto.',
            )
          else
            DdText(
              command.preview,
              key: const ValueKey<String>('review-command'),
              variant: DdTextVariant.mono,
            ),
          if (blockers.isNotEmpty) ...[
            const SizedBox(height: DdSpacing.sm),
            DdAlert(
              key: const ValueKey<String>('review-blockers'),
              message:
                  'No se puede iniciar todavía:\n- ${blockers.join('\n- ')}',
            ),
          ],
          const SizedBox(height: DdSpacing.md),
          if (state.isRunning) ...[
            DdText(
              state.phase == HashcatPhase.starting
                  ? 'Iniciando el trabajo…'
                  : 'El trabajo ya está en ejecución. Seguí el progreso en la '
                        'vista de ejecución.',
              variant: DdTextVariant.caption,
              color: AppColors.info,
            ),
            const SizedBox(height: DdSpacing.sm),
          ],
          DdButton(
            key: const ValueKey<String>('review-start'),
            label: state.isRunning ? 'En ejecución' : 'Iniciar',
            icon: Icons.play_arrow,
            selected: true,
            onPressed: state.canStart ? cubit.start : null,
          ),
          const SizedBox(height: DdSpacing.sm),
          const DdText(
            'El progreso se guarda automáticamente y se puede reanudar desde '
            '"Jobs guardados".',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  static String _captureSummary(HashcatHashSource hash) {
    final ssid = hash.ssid?.trim();
    final bssid = _bssidOf(hash);
    return [
      ssid == null || ssid.isEmpty ? hash.label : ssid,
      ?bssid,
      '${hash.hashCount} hashes',
    ].join(' · ');
  }

  static String? _bssidOf(HashcatHashSource hash) => hash.resolvedBssid;

  String _dictionarySummary(HashcatWordlist? wordlist) {
    if (state.useSsidDictionary) {
      return 'SSID del objetivo · ${state.ssidCandidates.length} candidatos';
    }
    if (wordlist == null) return 'Sin diccionario';
    return '${wordlist.name} · ${wordlist.source.label}';
  }

  String _rulesSummary() {
    final labels = <String>[];
    for (final id in state.selectedRuleIds) {
      final rule = HashcatRuleCatalog.byId(id);
      if (rule != null) labels.add(rule.label);
    }
    return labels.isEmpty ? 'Sin reglas' : labels.join(', ');
  }

  String _hashModeSummary(HashcatHashSource? hash) {
    final mode =
        state.draftConfig?.hashMode ??
        (hash?.hashPath == null
            ? null
            : HashcatModeDetector.detect(
                hash!.hashPath!,
                forced: state.hashModeOverride,
              ));
    return mode == null ? 'Sin detectar' : '$mode · WPA/PMKID';
  }
}
