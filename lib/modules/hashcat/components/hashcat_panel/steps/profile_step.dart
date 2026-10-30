import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';

/// Step 2: effort profile.
final class ProfileStep extends StatelessWidget {
  const ProfileStep({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Perfil',
            variant: DdTextVariant.label,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          for (final profile in HashcatEffortProfile.values) ...[
            if (profile != HashcatEffortProfile.values.first)
              const SizedBox(height: DdSpacing.sm),
            _profileCard(profile),
          ],
          const SizedBox(height: DdSpacing.sm),
          DdText(
            '-w controla la carga del equipo (1 = baja, 4 = máxima); la '
            'cobertura la definen las reglas. El perfil también fija -O; '
            'podés ajustar las reglas en Reglas.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          if (state.rulesCustomized)
            DdText(
              'Tus reglas personalizadas se mantienen al cambiar de perfil.',
              variant: DdTextVariant.caption,
              color: AppColors.primary,
            ),
        ],
      ),
    );
  }

  Widget _profileCard(HashcatEffortProfile profile) {
    final selected = profile == state.profile;
    final rules = HashcatRuleCatalog.all
        .where((rule) => profile.ruleIds.contains(rule.id))
        .map((rule) => rule.label)
        .join(', ');

    return HashcatOptionCard(
      key: ValueKey<String>('profile-${profile.id}'),
      selected: selected,
      onTap: () => cubit.applyProfile(profile),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(
            '${profile.label} · -w ${profile.workloadProfile}',
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            profile.description,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          DdText(
            _speedNote(profile),
            variant: DdTextVariant.caption,
            color: AppColors.info,
          ),
          DdText(
            '-O ${profile.optimizedKernel ? 'activado' : 'desactivado'} · '
            'Reglas: $rules',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  static String _speedNote(HashcatEffortProfile profile) {
    return switch (profile) {
      HashcatEffortProfile.light =>
        'Bajo consumo: el equipo se mantiene responsivo.',
      HashcatEffortProfile.balanced =>
        'Consumo moderado: la opción recomendada.',
      HashcatEffortProfile.intense =>
        'Más candidatos: más cobertura y más tiempo.',
      HashcatEffortProfile.maximum =>
        'Cobertura máxima: el equipo trabaja a plena carga.',
    };
  }
}
