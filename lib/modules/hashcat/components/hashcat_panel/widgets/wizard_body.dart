import 'package:flutter/material.dart';

import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/advanced_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/device_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/dictionary_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/hash_source_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/profile_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/review_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/rules_step.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

/// Exhaustive dispatch from the current wizard step to its widget.
///
/// The switch intentionally has no `default`: adding a step forces the compiler
/// to point at every place that must handle it.
final class WizardBody extends StatelessWidget {
  const WizardBody({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    return switch (state.step) {
      HashcatWizardStep.hashSource => HashSourceStep(
        state: state,
        cubit: cubit,
      ),
      HashcatWizardStep.profile => ProfileStep(state: state, cubit: cubit),
      HashcatWizardStep.dictionary => DictionaryStep(
        state: state,
        cubit: cubit,
      ),
      HashcatWizardStep.rules => RulesStep(state: state, cubit: cubit),
      HashcatWizardStep.device => DeviceStep(state: state, cubit: cubit),
      HashcatWizardStep.advanced => AdvancedStep(state: state, cubit: cubit),
      HashcatWizardStep.review => ReviewStep(state: state, cubit: cubit),
    };
  }
}
