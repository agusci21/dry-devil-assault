import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';

/// Línea de una sola fila (dos en la LCD compacta) de la vista de eventos.
///
/// Muestra exactamente `HH:MM:SS.mmm TAG <json>` sin reinterpretar el crudo.
/// [BettercapEvent.preview] ya escapa las secuencias ANSI para que el render no
/// interprete controles de terminal. La altura mínima es táctil (40 px).
final class EventLine extends StatelessWidget {
  const EventLine({
    super.key,
    required this.event,
    required this.onTap,
    this.selected = false,
  });

  final BettercapEvent event;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);

    return Semantics(
      button: true,
      selected: selected,
      label: event.renderLine,
      child: Material(
        color: selected ? AppColors.surfaceAlt : AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(
              horizontal: DdSpacing.xs,
              vertical: 2,
            ),
            child: DdText(
              event.renderLine,
              variant: DdTextVariant.mono,
              color: event.malformed
                  ? AppColors.warning
                  : AppColors.textPrimary,
              maxLines: compact ? 2 : 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}
