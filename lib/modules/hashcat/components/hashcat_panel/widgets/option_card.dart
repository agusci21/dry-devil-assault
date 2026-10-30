import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';

/// Tarjeta táctil seleccionable de los pasos del asistente.
///
/// Compone el contenido con widgets `Dd*`; la tarjeta aporta el área táctil
/// mínima, el borde de selección y el indicador de estado. `onTap` nulo deja la
/// tarjeta visible pero bloqueada (por ejemplo, una captura sin `.hc22000`).
final class HashcatOptionCard extends StatelessWidget {
  const HashcatOptionCard({
    super.key,
    required this.child,
    required this.selected,
    required this.onTap,
    this.toggle = false,
  });

  static const double _indicatorSize = 20;

  final Widget child;
  final bool selected;
  final VoidCallback? onTap;

  /// Usa un indicador de casilla en lugar del de opción única.
  final bool toggle;

  IconData get _indicator {
    if (toggle) {
      return selected ? Icons.check_box : Icons.check_box_outline_blank;
    }
    return selected ? Icons.radio_button_checked : Icons.radio_button_unchecked;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final indicatorColor = selected
        ? AppColors.primary
        : enabled
        ? AppColors.textSecondary
        : AppColors.textSecondary.withValues(alpha: 0.5);

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Material(
        color: selected ? AppColors.surfaceAlt : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppConstants.minTouchTarget,
            ),
            padding: const EdgeInsets.all(DdSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    _indicator,
                    color: indicatorColor,
                    size: _indicatorSize,
                  ),
                ),
                const SizedBox(width: DdSpacing.sm),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
