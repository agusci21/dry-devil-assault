import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

/// Step title, progress and navigation for the Hashcat wizard.
///
/// The header never starts a run: in the review step it only offers backward
/// navigation, while `ReviewStep` owns the primary action.
final class WizardHeader extends StatelessWidget {
  const WizardHeader({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    final step = state.step;
    final total = HashcatWizardStep.values.length;
    final position = step.index + 1;
    final previous = step.previous;

    return DdPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Paso $position/$total · ${step.label}',
            variant: DdTextVariant.heading,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: position / total,
              minHeight: 6,
              color: AppColors.primary,
              backgroundColor: AppColors.surfaceAlt,
            ),
          ),
          const SizedBox(height: DdSpacing.md),
          Row(
            children: [
              Expanded(
                child: DdButton(
                  label: 'Atrás',
                  icon: Icons.arrow_back,
                  onPressed: previous == null ? null : cubit.previousStep,
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdButton(
                  label: 'Siguiente',
                  icon: Icons.arrow_forward,
                  selected: true,
                  onPressed:
                      (step.next == null || step == HashcatWizardStep.review)
                      ? null
                      : cubit.nextStep,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
