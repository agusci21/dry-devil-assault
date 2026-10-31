import 'package:flutter/material.dart';

import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Resumen de solo lectura del plan (paso de revisión).
///
/// Prefiere el plan congelado por la validación y cae al borrador mientras el
/// plan todavía no existe. No depende del cubit: recibe el estado completo.
final class PlanSummary extends StatelessWidget {
  const PlanSummary({super.key, required this.state});

  final BettercapState state;

  @override
  Widget build(BuildContext context) {
    final draft = state.draft;
    final plan = state.plan;

    final interfaceName = plan?.interfaceName ?? state.effectiveInterface;
    final techniques =
        plan?.orderedTechniques ?? BettercapTechnique.ordered(draft.techniques);
    final targets = plan == null
        ? [for (final host in state.targetHosts) host.ipv4 ?? host.mac]
        : [for (final target in plan.targets) target.ipv4];
    final minutes = plan?.durationMinutes ?? draft.durationMinutes;

    return Container(
      key: const ValueKey<String>('bettercap-plan-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdInfoRow(
            label: 'Interfaz',
            value: interfaceName == null || interfaceName.isEmpty
                ? '—'
                : interfaceName,
            mono: true,
          ),
          DdInfoRow(
            label: 'Objetivos',
            value: targets.isEmpty ? '—' : targets.join(', '),
            mono: true,
          ),
          DdInfoRow(
            label: 'Técnicas',
            value: techniques.isEmpty
                ? '—'
                : [for (final technique in techniques) technique.label]
                      .join(', '),
          ),
          DdInfoRow(label: 'Duración', value: '$minutes min'),
          DdInfoRow(
            label: 'Exportación',
            value: state.exportEnabled ? 'Sí' : 'No',
          ),
        ],
      ),
    );
  }
}
