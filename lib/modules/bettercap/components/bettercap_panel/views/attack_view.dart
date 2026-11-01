import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/technique_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Pantalla simplificada de selección y ejecución de ataques.
///
/// Sustituye al antiguo asistente de plan: muestra las técnicas disponibles,
/// inicia el plan desde el chevron `>` de la cabecera con los objetivos
/// efectivos de [BettercapHostsView] y deja detenerlo en la misma pantalla. La
/// configuración avanzada queda pendiente.
final class BettercapAttackView extends StatelessWidget {
  const BettercapAttackView({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final active = _planActive(state.planPhase);
        final draft = state.draft;
        final selected = draft.techniques;
        final errors = <AppError>[
          if (state.error != null) state.error!,
          ...state.validationErrors,
        ];
        final count = state.effectiveTargetCount;
        final targets = state.selectsAllTargets
            ? 'Todos los objetivos ($count)'
            : '$count ${count == 1 ? 'objetivo' : 'objetivos'}';

        return Container(
          key: const ValueKey<String>('bettercap-view-attack'),
          child: DdScrollArea(
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  targets,
                  key: const ValueKey<String>('bettercap-attack-targets'),
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: DdSpacing.sm),
                const DdText(
                  'Ataques',
                  variant: DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const DdText(
                  'Elegí qué ejecutar contra los objetivos seleccionados.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(height: DdSpacing.xs),
                DdText(
                  selected.isEmpty
                      ? 'Ningún ataque seleccionado'
                      : selected.length == 1
                      ? '1 ataque seleccionado'
                      : '${selected.length} ataques seleccionados',
                  key: const ValueKey<String>('bettercap-attack-count'),
                  variant: DdTextVariant.label,
                  color: selected.isEmpty
                      ? AppColors.warning
                      : AppColors.primary,
                ),
                const SizedBox(height: DdSpacing.xs),
                for (final technique in BettercapTechnique.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DdSpacing.xs),
                    child: TechniqueCard(
                      key: ValueKey<String>(
                        'bettercap-technique-${technique.id}',
                      ),
                      technique: technique,
                      danger: technique.isDangerous,
                      selected: draft.isSelected(technique),
                      summary: _summaryFor(technique, draft),
                      onTap: active
                          ? null
                          : () => cubit.toggleTechnique(technique),
                    ),
                  ),
                if (draft.isSelected(BettercapTechnique.arpSpoof))
                  const DdText(
                    '⚠ ARP spoof interrumpe la conectividad y tarda en '
                    'restaurarse. Usalo solo en auditorías autorizadas.',
                    variant: DdTextVariant.caption,
                    color: AppColors.warning,
                  ),
                if (draft.isSelected(BettercapTechnique.dnsSpoof))
                  const DdText(
                    '⚠ DNS spoof todavía no tiene configuración de dominios; '
                    'la agregaremos en una próxima iteración.',
                    key: ValueKey<String>('bettercap-attack-dns-warning'),
                    variant: DdTextVariant.caption,
                    color: AppColors.warning,
                  ),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.xs),
                  DdAlert(
                    key: const ValueKey<String>('bettercap-attack-errors'),
                    message: [
                      for (final error in errors)
                        BettercapExceptionTexts.textForError(error),
                    ].join(' · '),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Resumen corto de los parámetros por defecto de [technique].
  String _summaryFor(BettercapTechnique technique, BettercapPlanDraft draft) {
    switch (technique) {
      case BettercapTechnique.arpSpoof:
        final arp = draft.arp;
        final interval = arp.intervalMs == null
            ? 'sin intervalo'
            : '${arp.intervalMs} ms';
        return 'Full duplex ${arp.fullDuplex ? 'sí' : 'no'} · $interval';
      case BettercapTechnique.arpBan:
        return 'Corta la conectividad de los objetivos';
      case BettercapTechnique.netSniff:
        final sniff = draft.sniff;
        final filter = sniff.filter.trim().isEmpty
            ? 'sin filtro'
            : sniff.filter.trim();
        return 'Filtro $filter · PCAP ${sniff.savePcap ? 'sí' : 'no'}';
      case BettercapTechnique.dnsSpoof:
        final dns = draft.dns;
        return 'Dominios ${dns.domains.join(', ')} · TTL ${dns.ttl}';
      case BettercapTechnique.httpProxy:
        final http = draft.http;
        return 'Puerto ${http.port} · Redirigir ${http.redirect ? 'sí' : 'no'}';
      case BettercapTechnique.httpsProxy:
        final https = draft.https;
        return 'Puerto ${https.port} · Redirigir '
            '${https.redirect ? 'sí' : 'no'}';
    }
  }
}

/// Indica si el plan sigue activo y sustituye los controles de inicio.
bool _planActive(BettercapPlanPhase phase) {
  return phase == BettercapPlanPhase.starting ||
      phase == BettercapPlanPhase.running ||
      phase == BettercapPlanPhase.stopping;
}
