import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/event_line.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/event_toolbar.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';

/// Vista `Eventos (crudo)` del panel Bettercap.
///
/// Renderiza una ventana de como máximo 120 eventos en un único [DdScrollArea].
/// No bloquea la vista cuando el motor está detenido: el último buffer recibido
/// sigue visible y la cabecera lo indica.
final class BettercapEventsView extends StatelessWidget {
  const BettercapEventsView({
    super.key,
    required this.cubit,
    this.onOpenDetail,
  });

  final BettercapCubit cubit;
  final ValueChanged<BettercapEvent>? onOpenDetail;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final events = state.visibleEvents;
        final engineStopped =
            state.engine == null &&
            state.enginePhase == BettercapEnginePhase.stopped;

        return Container(
          key: const ValueKey<String>('bettercap-view-events'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(state: state, engineStopped: engineStopped),
              const SizedBox(height: DdSpacing.xs),
              BettercapEventToolbar(
                state: state,
                onFilter: cubit.setEventFilter,
                onPause: cubit.pauseEvents,
                onResume: cubit.resumeEvents,
                onFollow: cubit.followLatest,
                onClear: cubit.clearEvents,
                onLatest: cubit.followLatest,
                onOlder: cubit.showPreviousEvents,
              ),
              if (state.droppedEvents > 0) ...[
                const SizedBox(height: DdSpacing.xs),
                const DdText(
                  'Sugerencia: baja verbose para no saturar el equipo',
                  variant: DdTextVariant.caption,
                  color: AppColors.warning,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: DdSpacing.xs),
              Expanded(
                child: DdScrollArea(
                  key: const ValueKey<String>('bettercap-events-list'),
                  buttonSize: 40,
                  child: events.isEmpty
                      ? _EmptyState(state: state, engineStopped: engineStopped)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final event in events)
                              EventLine(
                                key: ValueKey<String>(
                                  'bettercap-event-${event.seq}',
                                ),
                                event: event,
                                selected: state.selectedEvent?.seq == event.seq,
                                onTap: () {
                                  cubit.selectEvent(event);
                                  onOpenDetail?.call(event);
                                },
                              ),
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

/// Cabecera con título, contadores y aviso de motor detenido.
class _Header extends StatelessWidget {
  const _Header({required this.state, required this.engineStopped});

  final BettercapState state;
  final bool engineStopped;

  @override
  Widget build(BuildContext context) {
    final counters =
        'Recibidos ${state.receivedEvents} · '
        'Descartados ${state.droppedEvents} · '
        'Malformados ${state.malformedEvents} · '
        'Pausados ${state.pendingEvents}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Expanded(
              child: DdText(
                'Eventos (crudo)',
                variant: DdTextVariant.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (engineStopped)
              const Padding(
                padding: EdgeInsets.only(left: DdSpacing.xs),
                child: DdText(
                  'Motor detenido',
                  variant: DdTextVariant.caption,
                  color: AppColors.warning,
                  maxLines: 1,
                ),
              )
            else if (state.filter != BettercapEventFilter.all)
              Padding(
                padding: const EdgeInsets.only(left: DdSpacing.xs),
                child: DdText(
                  'Filtro: ${state.filter.label}',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                ),
              ),
          ],
        ),
        DdText(
          counters,
          key: const ValueKey<String>('bettercap-events-counters'),
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Estado vacío de la lista, consciente del filtro activo.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.state, required this.engineStopped});

  final BettercapState state;
  final bool engineStopped;

  @override
  Widget build(BuildContext context) {
    final subtitle = state.filter != BettercapEventFilter.all
        ? 'No hay eventos para el filtro ${state.filter.label}'
        : engineStopped
        ? 'Motor detenido: todavía no hay eventos en el buffer'
        : 'Los eventos aparecerán cuando el motor los reciba';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const DdText('Sin eventos todavía', variant: DdTextVariant.body),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            subtitle,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
