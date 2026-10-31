import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/host_list.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';

/// Vista de hosts activos del panel Bettercap.
///
/// Es la única vista expuesta por ahora. El appbar resume el contador y el
/// estado del motor; aquí quedan la lista de hosts, el contador de selección y
/// las alertas de error con su reintento.
final class BettercapHostsView extends StatelessWidget {
  const BettercapHostsView({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final ready = state.isEngineReady;
        final loading = state.hostsLoading;

        return Container(
          key: const ValueKey<String>('bettercap-view-hosts'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DdScrollArea(
                  buttonSize: 40,
                  hideControlsWhenNotScrollable: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.error != null) ...[
                        DdAlert(
                          message: BettercapExceptionTexts.textForError(
                            state.error!,
                          ),
                        ),
                        const SizedBox(height: DdSpacing.sm),
                      ],
                      if (state.hostsError != null) ...[
                        DdAlert(
                          message: BettercapExceptionTexts.textForError(
                            state.hostsError!,
                          ),
                          onRetry: () => cubit.refreshHosts(force: true),
                        ),
                        const SizedBox(height: DdSpacing.sm),
                      ],
                      if (state.hosts.isNotEmpty) ...[
                        DdText(
                          '${state.targetCount} de ${BettercapConstants.maxTargets} seleccionados',
                          key: const ValueKey<String>(
                            'bettercap-selection-count',
                          ),
                          variant: DdTextVariant.caption,
                          color: AppColors.textSecondary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: DdSpacing.xs),
                      ],
                      if (loading && state.hosts.isEmpty)
                        const DdProgress(label: 'Cargando hosts…')
                      else
                        HostList(
                          hosts: state.hosts,
                          selectedMacs: state.targetMacs,
                          onToggle: cubit.toggleTarget,
                          emptySubtitle: ready
                              ? 'Buscando hosts automáticamente…'
                              : 'Inicia el motor con el botón de la cabecera',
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
