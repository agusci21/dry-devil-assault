import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/plan_summary.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/module_chips.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';

/// Vista de ejecución de un plan Bettercap.
///
/// Muestra estado, tiempos, módulos y los últimos eventos mientras el plan
/// corre; al terminar reemplaza el directo por el resumen final y las acciones
/// de vuelta al plan o al historial. Todo vive en un único [DdScrollArea].
final class BettercapExecutionView extends StatelessWidget {
  const BettercapExecutionView({
    super.key,
    required this.cubit,
    this.onBackToPlan,
    this.onOpenHistory,
  });

  final BettercapCubit cubit;

  /// Vuelve al asistente de plan; si se omite se selecciona la vista Plan.
  final VoidCallback? onBackToPlan;

  /// Abre el historial; si se omite se selecciona la vista Sesión.
  final VoidCallback? onOpenHistory;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final phase = state.planPhase;
        final execution = state.execution;
        final plan = execution?.plan ?? state.plan;
        final active = _isActive(phase);
        final finished = _isFinished(phase);
        final targetCount = plan?.targets.length ?? state.targetCount;
        final canStop =
            state.plan != null &&
            !state.busy &&
            phase != BettercapPlanPhase.stopping;

        return Container(
          key: const ValueKey<String>('bettercap-view-execution'),
          child: DdScrollArea(
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _ExecutionHeader(state: state, plan: plan),
                const SizedBox(height: DdSpacing.xs),
                if (active)
                  DdButton(
                    key: const ValueKey<String>('bettercap-stop-plan'),
                    label: 'Detener plan',
                    icon: Icons.stop_circle_outlined,
                    danger: true,
                    onPressed: canStop ? cubit.stopPlan : null,
                  ),
                if (!active && !finished) ...[
                  const SizedBox(height: DdSpacing.xs),
                  const DdText(
                    'No hay una ejecución en curso.',
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
                ],
                const SizedBox(height: DdSpacing.sm),
                _ModulesSection(
                  state: state,
                  plan: plan,
                  targetCount: targetCount,
                ),
                const SizedBox(height: DdSpacing.sm),
                _RecentEvents(state: state),
                if (state.restoreWarning != null) ...[
                  const SizedBox(height: DdSpacing.sm),
                  DdAlert(
                    key: const ValueKey<String>(
                      'bettercap-execution-restore-warning',
                    ),
                    message: state.restoreWarning!,
                  ),
                ],
                if (state.error != null) ...[
                  const SizedBox(height: DdSpacing.sm),
                  DdAlert(
                    key: const ValueKey<String>('bettercap-execution-error'),
                    message: BettercapExceptionTexts.textForError(state.error!),
                  ),
                ],
                if (finished) ...[
                  const SizedBox(height: DdSpacing.sm),
                  const DdText(
                    'Resumen final',
                    variant: DdTextVariant.label,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  PlanSummary(state: state),
                  DdInfoRow(
                    label: 'Transcurrido',
                    value: _formatClock(state.elapsedSeconds),
                    mono: true,
                  ),
                  const SizedBox(height: DdSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: DdButton(
                          key: const ValueKey<String>('bettercap-back-to-plan'),
                          label: 'Volver al plan',
                          icon: Icons.arrow_back,
                          dense: true,
                          onPressed: () {
                            final callback = onBackToPlan;
                            if (callback != null) {
                              callback();
                              return;
                            }
                            cubit.selectView(BettercapView.plan);
                          },
                        ),
                      ),
                      const SizedBox(width: DdSpacing.xs),
                      Expanded(
                        child: DdButton(
                          key: const ValueKey<String>('bettercap-open-history'),
                          label: 'Ver historial',
                          icon: Icons.history,
                          dense: true,
                          onPressed: () {
                            final callback = onOpenHistory;
                            if (callback != null) {
                              callback();
                              return;
                            }
                            cubit.selectView(BettercapView.session);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Cabecera con estado, interfaz y contador de tiempo.
class _ExecutionHeader extends StatelessWidget {
  const _ExecutionHeader({required this.state, required this.plan});

  final BettercapState state;
  final BettercapPlan? plan;

  @override
  Widget build(BuildContext context) {
    final interfaceName =
        plan?.interfaceName ?? state.effectiveInterface ?? '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: DdStatusIndicator(
                key: const ValueKey<String>('bettercap-execution-status'),
                color: _phaseColor(state.planPhase),
                label: _phaseLabel(state.planPhase),
              ),
            ),
            DdText(
              key: const ValueKey<String>('bettercap-execution-time'),
              '${_formatClock(state.elapsedSeconds)} / '
              '${_formatClock(state.remainingSeconds)}',
              variant: DdTextVariant.mono,
              maxLines: 1,
            ),
          ],
        ),
        DdInfoRow(label: 'Interfaz', value: interfaceName, mono: true),
      ],
    );
  }
}

/// Sección de módulos y contador de objetivos.
class _ModulesSection extends StatelessWidget {
  const _ModulesSection({
    required this.state,
    required this.plan,
    required this.targetCount,
  });

  final BettercapState state;
  final BettercapPlan? plan;
  final int targetCount;

  @override
  Widget build(BuildContext context) {
    final modules = _modules(state.execution, plan);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const DdText(
          'Módulos',
          variant: DdTextVariant.label,
          color: AppColors.primary,
        ),
        const SizedBox(height: DdSpacing.xs),
        ModuleChips(modules: modules),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          key: const ValueKey<String>('bettercap-execution-targets'),
          '$targetCount/${BettercapConstants.maxTargets} objetivos',
          variant: DdTextVariant.caption,
          color: targetCount > 0
              ? AppColors.textPrimary
              : AppColors.textSecondary,
          maxLines: 1,
        ),
      ],
    );
  }
}

/// Panel con los tres eventos más recientes del buffer.
class _RecentEvents extends StatelessWidget {
  const _RecentEvents({required this.state});

  final BettercapState state;

  @override
  Widget build(BuildContext context) {
    final recent = _lastEvents(state);

    return DdPanel(
      key: const ValueKey<String>('bettercap-execution-events'),
      title: 'Últimos eventos',
      padding: const EdgeInsets.all(DdSpacing.sm),
      child: recent.isEmpty
          ? const DdText(
              'Sin eventos todavía',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final event in recent)
                  DdText(
                    event.renderLine,
                    key: ValueKey<String>(
                      'bettercap-execution-event-${event.seq}',
                    ),
                    variant: DdTextVariant.mono,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
    );
  }
}

/// Módulos a mostrar: los de la ejecución viva o las técnicas del plan.
List<BettercapModuleState> _modules(
  BettercapExecution? execution,
  BettercapPlan? plan,
) {
  if (execution != null && execution.modules.isNotEmpty) {
    return execution.modules;
  }
  if (plan == null) return const [];
  return [
    for (final id in plan.techniqueIds)
      BettercapModuleState(name: id, running: false),
  ];
}

/// Los tres eventos más recientes en orden cronológico de llegada.
List<BettercapEvent> _lastEvents(BettercapState state) {
  final source = state.events.isEmpty ? state.visibleEvents : state.events;
  const visible = 3;
  if (source.length <= visible) return source;
  return source.sublist(source.length - visible);
}

bool _isActive(BettercapPlanPhase phase) {
  return phase == BettercapPlanPhase.starting ||
      phase == BettercapPlanPhase.running ||
      phase == BettercapPlanPhase.stopping;
}

bool _isFinished(BettercapPlanPhase phase) {
  return phase == BettercapPlanPhase.finished ||
      phase == BettercapPlanPhase.failed;
}

/// Etiqueta de estado de la ejecución.
String _phaseLabel(BettercapPlanPhase phase) {
  return switch (phase) {
    BettercapPlanPhase.idle => 'Sin plan',
    BettercapPlanPhase.configuring => 'Configurando',
    BettercapPlanPhase.starting => 'Iniciando',
    BettercapPlanPhase.running => 'En ejecución',
    BettercapPlanPhase.stopping => 'Deteniendo',
    BettercapPlanPhase.finished => 'Finalizada',
    BettercapPlanPhase.failed => 'Fallida',
  };
}

/// Color del indicador según el estado de la ejecución.
Color _phaseColor(BettercapPlanPhase phase) {
  return switch (phase) {
    BettercapPlanPhase.idle ||
    BettercapPlanPhase.configuring => AppColors.textSecondary,
    BettercapPlanPhase.starting ||
    BettercapPlanPhase.stopping => AppColors.warning,
    BettercapPlanPhase.running => AppColors.primary,
    BettercapPlanPhase.finished => AppColors.success,
    BettercapPlanPhase.failed => AppColors.danger,
  };
}

/// Formatea segundos como `MM:SS` o `H:MM:SS` cuando hay horas.
String _formatClock(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final rest = seconds % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:${two(rest)}'
      : '${two(minutes)}:${two(rest)}';
}
