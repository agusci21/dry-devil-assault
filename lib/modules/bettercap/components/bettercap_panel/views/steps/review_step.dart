import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_hold_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/plan_summary.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_commands.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Paso 5 del asistente de plan: revisión y arranque.
///
/// Muestra el resumen congelado, los comandos exactos que se enviarán al motor,
/// la exportación y el botón de mantener para iniciar. Todo
/// el contenido vive en un único [DdScrollArea].
final class BettercapReviewStep extends StatelessWidget {
  const BettercapReviewStep({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final plan = state.plan;
        final commands = plan == null
            ? const <String>[]
            : BettercapCommandBuilder.buildStart(plan);
        final canStart = state.isEngineReady && plan != null && !state.busy;

        return DdScrollArea(
          key: const ValueKey<String>('bettercap-step-review'),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              PlanSummary(state: state),
              const SizedBox(height: DdSpacing.sm),
              const DdText(
                'Comandos de inicio',
                variant: DdTextVariant.label,
                color: AppColors.primary,
              ),
              const SizedBox(height: DdSpacing.xs),
              if (plan == null)
                const DdText(
                  'Valida el plan para ver los comandos.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                )
              else
                Container(
                  key: const ValueKey<String>('bettercap-plan-commands'),
                  padding: const EdgeInsets.all(DdSpacing.xs),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final command in commands)
                        DdText(
                          command,
                          variant: DdTextVariant.mono,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              if ((state.plan?.techniques.contains(
                        BettercapTechnique.arpSpoof,
                      ) ??
                      false) ||
                  state.draft.isSelected(BettercapTechnique.arpSpoof)) ...[
                const SizedBox(height: DdSpacing.sm),
                const DdText(
                  '⚠ ARP interrumpe la conectividad y tarda en restaurarse.',
                  variant: DdTextVariant.caption,
                  color: AppColors.warning,
                ),
              ],
              const SizedBox(height: DdSpacing.sm),
              DdButton(
                key: const ValueKey<String>('bettercap-export'),
                label: state.exportEnabled
                    ? 'Exportar eventos: Sí'
                    : 'Exportar eventos: No',
                icon: Icons.save_alt,
                dense: true,
                selected: state.exportEnabled,
                onPressed: () => cubit.setExportEnabled(!state.exportEnabled),
              ),
              const SizedBox(height: DdSpacing.sm),
              DdHoldButton(
                holdKey: const ValueKey<String>('bettercap-start-hold'),
                label: 'Mantener para iniciar',
                icon: Icons.play_arrow,
                holdDuration: BettercapConstants.holdToStart,
                enabled: canStart,
                onHold: cubit.startPlan,
              ),
              if (state.error != null) ...[
                const SizedBox(height: DdSpacing.sm),
                DdAlert(
                  message: BettercapExceptionTexts.textForError(state.error!),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
