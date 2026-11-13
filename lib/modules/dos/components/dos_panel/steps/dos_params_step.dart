import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_param_field.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

/// Step 4: remaining technique parameters generated from the catalog.
///
/// Parameters already edited in the target step are skipped; advanced ones are
/// folded into a collapsed panel to keep the 480x320 screen usable.
final class DosParamsStep extends StatelessWidget {
  const DosParamsStep({
    super.key,
    required this.spec,
    required this.params,
    required this.onChanged,
    this.interfaceOptions = const [],
  });

  /// Edited by [DosTargetStep] because they depend on the target/interface.
  static const Set<String> _targetManagedParams = {
    'port',
    'path',
    'interface',
    'bssid',
    'client',
    'spoofSource',
  };

  final DosTechniqueSpec spec;
  final Map<String, Object?> params;
  final void Function(String name, Object? value) onChanged;
  final List<String> interfaceOptions;

  @override
  Widget build(BuildContext context) {
    final visible = [
      for (final param in spec.params)
        if (!_targetManagedParams.contains(param.name) ||
            (param.name == 'port' && param.advanced))
          param,
    ];
    final basic = [
      for (final param in visible)
        if (!param.advanced) param,
    ];
    final advanced = [
      for (final param in visible)
        if (param.advanced) param,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(spec.label, variant: DdTextVariant.heading),
        const SizedBox(height: DdSpacing.xs),
        const DdText(
          'Ajusta la intensidad de la prueba. Los valores iniciales son '
          'conservadores; la app no impone topes adicionales.',
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        if (visible.isEmpty)
          const DdText(
            'Esta técnica no tiene parámetros adicionales. Pulsa Continuar.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
        for (final param in basic)
          Padding(
            padding: const EdgeInsets.only(bottom: DdSpacing.sm),
            child: _field(param),
          ),
        if (advanced.isNotEmpty)
          DdExpansionPanel(
            title: 'Opciones avanzadas',
            subtitle: '${advanced.length} parámetro(s)',
            icon: Icons.tune,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final param in advanced)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DdSpacing.sm),
                    child: _field(param),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _field(DosParamSpec param) {
    return DosParamField(
      spec: param,
      value: params[param.name],
      interfaceOptions: interfaceOptions,
      onChanged: (next) => onChanged(param.name, next),
    );
  }
}
