import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';

/// Step 4: rule selection.
final class RulesStep extends StatelessWidget {
  const RulesStep({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      title: 'Reglas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Cada regla muta los candidatos del diccionario.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdText(
            state.rulesCustomized
                ? 'Reglas personalizadas'
                : 'Reglas del perfil ${state.profile.label}',
            variant: DdTextVariant.label,
            color: AppColors.primary,
          ),
          if (state.rulesCustomized) ...[
            const SizedBox(height: DdSpacing.sm),
            DdButton(
              label: 'Restablecer reglas del perfil',
              icon: Icons.restart_alt,
              dense: true,
              onPressed: cubit.resetRulesToProfile,
            ),
          ],
          const SizedBox(height: DdSpacing.sm),
          for (final rule in HashcatRuleCatalog.all) ...[
            if (rule != HashcatRuleCatalog.all.first)
              const SizedBox(height: DdSpacing.sm),
            _ruleCard(rule),
          ],
          if (state.selectedRuleIds.isEmpty) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(
              message:
                  'No hay reglas seleccionadas: se probará el diccionario sin '
                  'mutaciones.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _ruleCard(HashcatRule rule) {
    final selected = state.selectedRuleIds.contains(rule.id);

    return HashcatOptionCard(
      key: ValueKey<String>('rule-${rule.id}'),
      selected: selected,
      toggle: true,
      onTap: () => cubit.toggleRule(rule.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(
            rule.label,
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            rule.id == 'ssidSuffix'
                ? 'Añade sufijos y variantes del nombre de la red al SSID.'
                : rule.description,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          DdText(
            rule.fileName,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
