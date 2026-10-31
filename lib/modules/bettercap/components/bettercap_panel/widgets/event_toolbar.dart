import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';

/// Toolbar de la vista de eventos crudos.
///
/// Es un widget sin estado y sin dependencia directa del cubit: recibe el estado
/// y los callbacks, lo que permite probar filtros, pausa, seguimiento, limpieza
/// y paginación de forma aislada.
final class BettercapEventToolbar extends StatelessWidget {
  const BettercapEventToolbar({
    super.key,
    required this.state,
    required this.onFilter,
    required this.onPause,
    required this.onResume,
    required this.onFollow,
    required this.onClear,
    required this.onLatest,
    required this.onOlder,
  });

  final BettercapState state;
  final ValueChanged<BettercapEventFilter> onFilter;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onFollow;
  final VoidCallback onClear;
  final VoidCallback onLatest;
  final VoidCallback onOlder;

  @override
  Widget build(BuildContext context) {
    final pending = state.pendingEvents;
    final pauseLabel = state.paused
        ? pending > 0
              ? 'Reanudar +$pending'
              : 'Reanudar'
        : 'Pausar';
    final canClear = state.events.isNotEmpty || state.receivedEvents > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final filter in BettercapEventFilter.values) ...[
              if (filter.index > 0) const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdButton(
                  key: ValueKey<String>(
                    'bettercap-events-filter-${filter.name}',
                  ),
                  label: filter.label,
                  dense: true,
                  selected: state.filter == filter,
                  onPressed: () => onFilter(filter),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        Row(
          children: [
            Expanded(
              child: DdButton(
                key: const ValueKey<String>('bettercap-events-pause'),
                label: pauseLabel,
                icon: state.paused ? Icons.play_arrow : Icons.pause,
                dense: true,
                selected: state.paused,
                onPressed: state.paused ? onResume : onPause,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Expanded(
              child: DdButton(
                key: const ValueKey<String>('bettercap-events-follow'),
                label: 'Auto-seguir',
                icon: Icons.vertical_align_bottom,
                dense: true,
                selected: state.follow,
                onPressed: onFollow,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Expanded(
              child: DdButton(
                key: const ValueKey<String>('bettercap-events-clear'),
                label: 'Limpiar',
                icon: Icons.delete_outline,
                dense: true,
                danger: canClear,
                onPressed: canClear ? onClear : null,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Expanded(
              child: DdButton(
                key: const ValueKey<String>('bettercap-events-latest'),
                label: 'Ir al final',
                icon: Icons.last_page,
                dense: true,
                onPressed: onLatest,
              ),
            ),
          ],
        ),
        if (state.olderEventsCount > 0) ...[
          const SizedBox(height: DdSpacing.xs),
          DdButton(
            key: const ValueKey<String>('bettercap-events-older'),
            label: 'Ver anteriores (${state.olderEventsCount})',
            icon: Icons.history,
            dense: true,
            onPressed: onOlder,
          ),
        ],
      ],
    );
  }
}
