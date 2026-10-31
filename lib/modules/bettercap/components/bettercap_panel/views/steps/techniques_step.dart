import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/technique_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Paso 3 del asistente de plan: selección de técnicas.
///
/// Cada tarjeta alterna la técnica en el borrador y muestra un resumen de una
/// línea de sus parámetros actuales. El setup implícito (`net.recon` +
/// `net.probe`) no es seleccionable y se documenta como pie.
final class BettercapTechniquesStep extends StatelessWidget {
  const BettercapTechniquesStep({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final draft = state.draft;

        return DdScrollArea(
          key: const ValueKey<String>('bettercap-step-techniques'),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DdText(
                '${draft.techniques.length} técnicas seleccionadas',
                variant: DdTextVariant.label,
                color: draft.techniques.isEmpty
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
                    danger: technique == BettercapTechnique.arpSpoof,
                    selected: draft.isSelected(technique),
                    summary: _summaryFor(technique, draft),
                    onTap: () => cubit.toggleTechnique(technique),
                  ),
                ),
              const SizedBox(height: DdSpacing.xs),
              const DdText(
                'Setup implícito: net.recon on + net.probe on',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Resumen corto de los parámetros actuales de [technique].
  String _summaryFor(BettercapTechnique technique, BettercapPlanDraft draft) {
    switch (technique) {
      case BettercapTechnique.arpSpoof:
        final arp = draft.arp;
        final interval = arp.intervalMs == null
            ? 'sin intervalo'
            : '${arp.intervalMs} ms';
        return 'Full duplex ${arp.fullDuplex ? 'sí' : 'no'} · $interval';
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
