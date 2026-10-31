import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Paso 2 del asistente de plan: objetivos seleccionados.
///
/// Los objetivos se eligen en la vista Hosts; aquí solo se revisan y se quitan
/// individualmente. Muestra un aviso cuando la selección no es ejecutable.
final class BettercapTargetsStep extends StatelessWidget {
  const BettercapTargetsStep({
    super.key,
    required this.cubit,
    this.onOpenHosts,
  });

  final BettercapCubit cubit;

  /// Navega a la vista Hosts para elegir objetivos.
  final VoidCallback? onOpenHosts;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final targets = state.targetHosts;
        final count = targets.length;

        return DdScrollArea(
          key: const ValueKey<String>('bettercap-step-targets'),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DdText(
                      '$count/${BettercapConstants.maxTargets} objetivos',
                      variant: DdTextVariant.label,
                      color: count == 0 || count > BettercapConstants.maxTargets
                          ? AppColors.warning
                          : AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DdSpacing.xs),
              if (count == 0)
                const DdText(
                  'Selecciona al menos un objetivo en la vista Hosts.',
                  variant: DdTextVariant.caption,
                  color: AppColors.warning,
                )
              else if (count > BettercapConstants.maxTargets)
                const DdText(
                  'Máximo 16 objetivos',
                  variant: DdTextVariant.caption,
                  color: AppColors.warning,
                )
              else
                const DdText(
                  'Solo hosts con IPv4; ARP no opera sobre IPv6.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
              const SizedBox(height: DdSpacing.sm),
              if (targets.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: DdSpacing.sm),
                  child: DdText(
                    'Esta planificación exige al menos un equipo concreto.',
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
                )
              else
                for (final host in targets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DdSpacing.xs),
                    child: _TargetTile(host: host, cubit: cubit),
                  ),
              const SizedBox(height: DdSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: DdButton(
                      key: const ValueKey<String>(
                        'bettercap-plan-clear-targets',
                      ),
                      label: 'Limpiar objetivos',
                      icon: Icons.delete_sweep_outlined,
                      dense: true,
                      onPressed: count > 0 ? cubit.clearTargets : null,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.xs),
                  Expanded(
                    child: DdButton(
                      key: const ValueKey<String>('bettercap-plan-open-hosts'),
                      label: 'Ir a Hosts',
                      icon: Icons.devices_other,
                      dense: true,
                      onPressed: onOpenHosts,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Fila de un objetivo con su acción de quitar.
class _TargetTile extends StatelessWidget {
  const _TargetTile({required this.host, required this.cubit});

  final BettercapHost host;
  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    final name = host.hostname?.trim();
    final label = name == null || name.isEmpty ? host.displayName : name;

    return Container(
      key: ValueKey<String>('bettercap-plan-target-${host.mac}'),
      padding: const EdgeInsets.only(left: DdSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_box, size: 20, color: AppColors.primary),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  host.ipv4 ?? host.mac,
                  variant: DdTextVariant.mono,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                DdText(
                  label,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          DdIconButton(
            key: ValueKey<String>('bettercap-plan-target-remove-${host.mac}'),
            icon: Icons.close,
            size: 40,
            onPressed: () => cubit.toggleTarget(host.mac),
          ),
        ],
      ),
    );
  }
}
