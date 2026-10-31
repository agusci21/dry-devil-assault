import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';

/// Chips compactos con el estado de los módulos de una ejecución Bettercap.
///
/// Los módulos encendidos usan el color primario y los apagados el secundario.
/// La clave de cada chip es `bettercap-module-<name>` para los widget tests.
final class ModuleChips extends StatelessWidget {
  const ModuleChips({super.key, required this.modules});

  final List<BettercapModuleState> modules;

  @override
  Widget build(BuildContext context) {
    if (modules.isEmpty) {
      return const DdText(
        'Sin módulos activos',
        variant: DdTextVariant.caption,
        color: AppColors.textSecondary,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Wrap(
      key: const ValueKey<String>('bettercap-module-chips'),
      spacing: DdSpacing.xs,
      runSpacing: DdSpacing.xs,
      children: [for (final module in modules) _ModuleChip(module: module)],
    );
  }
}

/// Chip individual de un módulo, con icono de estado y nombre monoespaciado.
class _ModuleChip extends StatelessWidget {
  const _ModuleChip({required this.module});

  final BettercapModuleState module;

  @override
  Widget build(BuildContext context) {
    final running = module.running;
    final color = running ? AppColors.primary : AppColors.textSecondary;

    return Semantics(
      label: '${module.name} ${running ? 'activo' : 'inactivo'}',
      child: Container(
        key: ValueKey<String>('bettercap-module-${module.name}'),
        padding: const EdgeInsets.symmetric(
          horizontal: DdSpacing.sm,
          vertical: 2,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: running ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              running ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 12,
              color: color,
            ),
            const SizedBox(width: 2),
            DdText(
              module.name,
              variant: DdTextVariant.caption,
              color: color,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
