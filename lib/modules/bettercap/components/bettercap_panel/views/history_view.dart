import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/run_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

/// Vista de historial de ejecuciones Bettercap.
///
/// Muestra como máximo [BettercapConstants.historyLimit] tarjetas en orden de
/// persistencia (la más reciente primero). El scroll se envuelve en un único
/// [DdScrollArea] con botones para uso táctil.
final class BettercapHistoryView extends StatelessWidget {
  const BettercapHistoryView({super.key, required this.cubit, this.onBack});

  final BettercapCubit cubit;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final runs = state.history.length <= BettercapConstants.historyLimit
            ? state.history
            : state.history.sublist(0, BettercapConstants.historyLimit);

        return Container(
          key: const ValueKey<String>('bettercap-view-history'),
          child: DdScrollArea(
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DdText(
                        'Historial (${runs.length})',
                        key: const ValueKey<String>('bettercap-history-count'),
                        variant: DdTextVariant.heading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(
                      width: 108,
                      child: DdButton(
                        key: const ValueKey<String>('bettercap-history-back'),
                        label: 'Volver',
                        icon: Icons.arrow_back,
                        dense: true,
                        onPressed: () {
                          final callback = onBack;
                          if (callback != null) {
                            callback();
                            return;
                          }
                          cubit.selectView(BettercapView.session);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DdSpacing.sm),
                if (runs.isEmpty)
                  const _EmptyHistory()
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < runs.length; index++) ...[
                        if (index > 0) const SizedBox(height: DdSpacing.xs),
                        BettercapRunCard(
                          key: ValueKey<String>(
                            'bettercap-run-${runs[index].id}',
                          ),
                          run: runs[index],
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Estado vacío del historial.
class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(
            'Sin ejecuciones registradas',
            key: ValueKey<String>('bettercap-history-empty'),
            variant: DdTextVariant.body,
          ),
          SizedBox(height: DdSpacing.xs),
          DdText(
            'Las ejecuciones aparecerán al terminar un plan.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
