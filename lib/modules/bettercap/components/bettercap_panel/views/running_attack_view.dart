import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/host_list.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';

/// Pantalla independiente de «Ataque en curso».
///
/// No modifica la pantalla de creación: sólo consulta el plan ya lanzado,
/// muestra información que la creación no tiene (tiempo, módulos activos,
/// inicio) y permite sumar o quitar objetivos. Aplicar cambios reinicia el
/// plan porque Bettercap no reconfigura los módulos en caliente.
final class BettercapRunningAttackView extends StatelessWidget {
  const BettercapRunningAttackView({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final plan = state.plan;
        final execution = state.execution;
        final modules = execution?.runningModules ?? const <String>[];

        return Container(
          key: const ValueKey<String>('bettercap-view-running'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DdScrollArea(
                  buttonSize: 40,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DdText(
                        plan == null
                            ? 'Sin ataque'
                            : state.isAttackActive
                            ? 'Ataque en curso'
                            : 'Ataque detenido',
                        variant: DdTextVariant.heading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (plan == null)
                        const DdText(
                          'Creá un ataque desde la pantalla Ataque.',
                          variant: DdTextVariant.caption,
                          color: AppColors.textSecondary,
                        )
                      else ...[
                        DdText(
                          '${state.planPhase.label} · '
                          '${state.timeLabel ?? '—'}',
                          key: const ValueKey<String>(
                            'bettercap-running-plan-label',
                          ),
                          variant: DdTextVariant.caption,
                          color: state.error != null
                              ? AppColors.danger
                              : state.isEngineReady
                              ? AppColors.textSecondary
                              : AppColors.warning,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: DdSpacing.xs),
                        DdInfoRow(
                          label: 'Estado',
                          value: state.planPhase.label,
                        ),
                        DdInfoRow(
                          label: 'Tiempo',
                          value: state.timeLabel ?? '—',
                          mono: true,
                        ),
                        DdInfoRow(
                          label: 'Duración',
                          value: _durationLabel(plan.durationMinutes),
                        ),
                        DdInfoRow(
                          label: 'Interfaz',
                          value: plan.interfaceName.isEmpty
                              ? state.effectiveInterface ?? '—'
                              : plan.interfaceName,
                        ),
                        DdInfoRow(
                          label: 'Técnicas',
                          value: plan.orderedTechniques
                              .map((technique) => technique.label)
                              .join(', '),
                        ),
                        DdInfoRow(
                          label: 'Objetivos',
                          value: '${plan.targets.length}',
                        ),
                        DdInfoRow(
                          label: 'Módulos',
                          value: modules.isEmpty ? '—' : modules.join(', '),
                        ),
                        DdInfoRow(
                          label: 'Eventos',
                          value: '${state.receivedEvents}',
                        ),
                        DdInfoRow(
                          label: 'Iniciado',
                          value: _clock(execution?.startedAt),
                          mono: true,
                        ),
                      ],
                      if (state.error != null) ...[
                        const SizedBox(height: DdSpacing.xs),
                        DdAlert(
                          key: const ValueKey<String>(
                            'bettercap-running-error',
                          ),
                          message: BettercapExceptionTexts.textForError(
                            state.error!,
                          ),
                        ),
                      ],
                      if (plan != null && state.isAttackActive) ...[
                        const SizedBox(height: DdSpacing.xs),
                        const DdText(
                          'Sumá o quitá objetivos y usá Aplicar cambios en la '
                          'barra superior: el ataque se reinicia con la nueva '
                          'lista y el tiempo vuelve a cero.',
                          variant: DdTextVariant.caption,
                          color: AppColors.textSecondary,
                        ),
                      ],
                      if (plan != null) ...[
                        const SizedBox(height: DdSpacing.sm),
                        const DdText('Objetivos', variant: DdTextVariant.label),
                        const SizedBox(height: DdSpacing.xs),
                        HostList(
                          hosts: state.allTargetHosts,
                          selectedMacs: state.effectiveTargetMacs,
                          onToggle: cubit.toggleTarget,
                          emptyTitle: 'Sin hosts',
                          emptySubtitle: 'El motor todavía no detectó hosts',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Etiqueta legible de la duración configurada.
String _durationLabel(int minutes) {
  if (minutes <= 0) return 'Sin límite';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}

/// Hora local `HH:MM:SS` del inicio de la ejecución.
String _clock(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}
