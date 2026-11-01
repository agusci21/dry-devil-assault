import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';

/// Pantalla independiente de eventos agrupados por tag.
///
/// En la LCD de 480x320 una lista plana de cientos de líneas es ilegible; cada
/// tag se colapsa en un [DdExpansionPanel] con su contador y sólo el primero
/// (si es corto) arranca abierto. No sustituye a la vista cruda existente.
final class BettercapGroupedEventsView extends StatelessWidget {
  const BettercapGroupedEventsView({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final groups = _groupEvents(state.events);

        return Container(
          key: const ValueKey<String>('bettercap-view-grouped-events'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DdText(
                'Eventos',
                variant: DdTextVariant.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              DdText(
                '${state.receivedEvents} recibidos · '
                '${state.droppedEvents} descartados',
                key: const ValueKey<String>(
                  'bettercap-grouped-events-counters',
                ),
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: DdSpacing.xs),
              Expanded(
                child: DdScrollArea(
                  buttonSize: 40,
                  child: groups.isEmpty
                      ? const Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DdText(
                              'Sin eventos todavía',
                              variant: DdTextVariant.body,
                            ),
                            SizedBox(height: DdSpacing.xs),
                            DdText(
                              'Los eventos aparecerán agrupados por tag cuando '
                              'el motor los reciba',
                              variant: DdTextVariant.caption,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (
                              var index = 0;
                              index < groups.length;
                              index++
                            ) ...[
                              if (index > 0)
                                const SizedBox(height: DdSpacing.xs),
                              _EventGroupPanel(
                                group: groups[index],
                                initiallyExpanded:
                                    index == 0 && groups[index].count <= 3,
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Eventos de un mismo tag, en el orden en que llegaron.
final class _EventGroup {
  const _EventGroup(this.tag, this.events);

  final String tag;
  final List<BettercapEvent> events;

  int get count => events.length;

  BettercapEvent get last => events.last;
}

/// Panel colapsable de un tag con sus 8 eventos más recientes.
class _EventGroupPanel extends StatelessWidget {
  const _EventGroupPanel({
    required this.group,
    required this.initiallyExpanded,
  });

  final _EventGroup group;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final recent = group.events.reversed.take(8).toList(growable: false);

    return DdExpansionPanel(
      key: ValueKey<String>('bettercap-event-group-${group.tag}'),
      title: '${group.tag} (${group.count})',
      subtitle: 'Último ${group.last.timeLabel}',
      icon: Icons.bolt,
      initiallyExpanded: initiallyExpanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final event in recent)
            Padding(
              padding: const EdgeInsets.only(bottom: DdSpacing.xs),
              child: DdText(
                event.renderLine,
                key: ValueKey<String>('bettercap-grouped-event-${event.seq}'),
                variant: DdTextVariant.mono,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }
}

/// Agrupa por tag preservando el orden y ordena por cantidad descendente.
List<_EventGroup> _groupEvents(List<BettercapEvent> events) {
  final byTag = <String, List<BettercapEvent>>{};
  for (final event in events) {
    byTag.putIfAbsent(event.displayTag, () => []).add(event);
  }
  final groups = [
    for (final entry in byTag.entries) _EventGroup(entry.key, entry.value),
  ];
  groups.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.tag.compareTo(b.tag);
  });
  return groups;
}
