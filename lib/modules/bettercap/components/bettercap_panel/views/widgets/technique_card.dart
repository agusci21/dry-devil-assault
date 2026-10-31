import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Tarjeta táctil de selección de una técnica del plan.
///
/// Es un widget sin estado ni dependencia del cubit: recibe la técnica, si está
/// seleccionada, un resumen de sus parámetros y el callback de alternancia. El
/// área completa es tocable y cumple el mínimo de 48 lpx.
final class TechniqueCard extends StatelessWidget {
  const TechniqueCard({
    super.key,
    required this.technique,
    required this.selected,
    required this.onTap,
    this.summary,
    this.danger = false,
  });

  /// Técnica representada por la tarjeta.
  final BettercapTechnique technique;

  /// Indica si la técnica forma parte del borrador.
  final bool selected;

  /// Alterna la selección; `null` deja la tarjeta deshabilitada.
  final VoidCallback? onTap;

  /// Resumen de una línea de los parámetros actuales.
  final String? summary;

  /// Usa el acento de peligro (por ejemplo, ARP spoof).
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final accent = danger ? AppColors.danger : AppColors.primary;
    final enabled = onTap != null;
    final summaryText = summary?.trim();

    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: '${technique.label}. ${technique.description}',
      child: Material(
        color: selected ? AppColors.surfaceAlt : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected ? accent : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DdSpacing.sm,
                vertical: DdSpacing.xs,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      selected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: selected
                          ? accent
                          : AppColors.textSecondary.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(width: DdSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: DdText(
                                technique.label,
                                variant: DdTextVariant.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (danger)
                              const Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                                color: AppColors.danger,
                              ),
                          ],
                        ),
                        DdText(
                          technique.description,
                          variant: DdTextVariant.caption,
                          color: AppColors.textSecondary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (summaryText != null && summaryText.isNotEmpty)
                          DdText(
                            summaryText,
                            variant: DdTextVariant.caption,
                            color: selected ? accent : AppColors.textSecondary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
