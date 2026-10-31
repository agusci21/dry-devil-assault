import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';

/// Tarjeta compacta con el resumen de una ejecución terminada.
///
/// Se usa tanto en el panel plegable de Sesión como en la vista Historial. El
/// [onTap] es opcional: la vista Historial no necesita detalle en el MVP.
final class BettercapRunCard extends StatelessWidget {
  const BettercapRunCard({super.key, required this.run, this.onTap});

  final BettercapRun run;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = DdPanel(
      padding: const EdgeInsets.all(DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: DdText(
                  _formatDate(run.startedAt),
                  key: const ValueKey<String>('bettercap-run-date'),
                  variant: DdTextVariant.mono,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DdText(
                run.result.label,
                key: const ValueKey<String>('bettercap-run-result'),
                variant: DdTextVariant.label,
                color: run.result == BettercapRunResult.failed
                    ? AppColors.danger
                    : AppColors.success,
                maxLines: 1,
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            '${run.interfaceName} · ${_formatDuration(run.durationSeconds)}',
            key: const ValueKey<String>('bettercap-run-interface'),
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          DdText(
            'Motivo: ${run.reason.label} · '
            '${run.targets.length} ${run.targets.length == 1 ? 'objetivo' : 'objetivos'}',
            key: const ValueKey<String>('bettercap-run-reason'),
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          DdText(
            'Técnicas: ${_techniques(run)}',
            key: const ValueKey<String>('bettercap-run-techniques'),
            variant: DdTextVariant.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (run.eventTotal > 0)
            DdText(
              'Eventos: ${run.eventTotal}',
              key: const ValueKey<String>('bettercap-run-events'),
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
            ),
          if (run.errorCode != null)
            DdText(
              BettercapExceptionTexts.textFor(run.errorCode),
              key: const ValueKey<String>('bettercap-run-error'),
              variant: DdTextVariant.caption,
              color: AppColors.danger,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          if (run.exportPath != null)
            DdText(
              'Exportado: ${run.exportPath}',
              key: const ValueKey<String>('bettercap-run-export'),
              variant: DdTextVariant.mono,
              color: AppColors.info,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );

    if (onTap == null) return card;

    return Semantics(
      button: true,
      label: 'Ejecución ${run.id}',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, child: card),
      ),
    );
  }
}

/// Técnicas legibles en el orden declarado por el dominio.
String _techniques(BettercapRun run) {
  final techniques = run.orderedTechniques;
  if (techniques.isEmpty) return '—';
  return techniques.map((technique) => technique.label).join(', ');
}

/// Fecha local en formato estable `dd/MM/yyyy HH:mm`.
String _formatDate(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year} '
      '${two(value.hour)}:${two(value.minute)}';
}

/// Duración como `MM:SS` o `H:MM:SS` cuando supera la hora.
String _formatDuration(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final rest = seconds % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:${two(rest)}'
      : '${two(minutes)}:${two(rest)}';
}
