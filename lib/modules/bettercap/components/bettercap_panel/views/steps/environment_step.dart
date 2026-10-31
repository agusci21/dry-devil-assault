import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_number_stepper.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/interface_selector.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';

/// Paso 1 del asistente de plan: entorno de ejecución.
///
/// Agrupa interfaz, duración y estado del motor. Todo el
/// contenido vive en un único [DdScrollArea].
final class BettercapEnvironmentStep extends StatelessWidget {
  const BettercapEnvironmentStep({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final draft = state.draft;
        final ready = state.isEngineReady;
        final phaseLabel = state.enginePhase.label;

        return DdScrollArea(
          key: const ValueKey<String>('bettercap-step-environment'),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const DdText('Interfaz', variant: DdTextVariant.label),
              const SizedBox(height: DdSpacing.xs),
              BettercapInterfaceSelector(
                interfaces: state.interfaces,
                selected: state.effectiveInterface,
                enabled: !state.busy,
                onSelect: cubit.selectInterface,
              ),
              const SizedBox(height: DdSpacing.sm),
              DdNumberStepper(
                key: const ValueKey<String>('bettercap-duration'),
                label: 'Duración',
                display: '${draft.durationMinutes} min',
                decrementKey: const ValueKey<String>('bettercap-duration-dec'),
                incrementKey: const ValueKey<String>('bettercap-duration-inc'),
                onStep: (delta) {
                  final next = draft.durationMinutes + delta;
                  if (next < BettercapConstants.minPlanMinutes ||
                      next > BettercapConstants.maxPlanMinutes) {
                    return;
                  }
                  cubit.updateDraft(draft.copyWith(durationMinutes: next));
                },
              ),
              const SizedBox(height: DdSpacing.sm),
              const DdText(
                'Auto-parada obligatoria al agotar la duración.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              DdStatusIndicator(
                key: const ValueKey<String>('bettercap-plan-engine'),
                color: ready ? AppColors.success : AppColors.warning,
                label: 'Motor: $phaseLabel',
              ),
            ],
          ),
        );
      },
    );
  }
}
