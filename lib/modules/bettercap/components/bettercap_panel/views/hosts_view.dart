import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/host_list.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Vista de hosts activos del panel Bettercap.
///
/// Es la única vista expuesta por ahora. El appbar resume el contador y el
/// estado del motor; aquí solo quedan las acciones mínimas para poblarlo y la
/// lista con acceso al detalle.
final class BettercapHostsView extends StatelessWidget {
  const BettercapHostsView({super.key, required this.cubit, this.onOpenDetail});

  final BettercapCubit cubit;
  final ValueChanged<BettercapHost>? onOpenDetail;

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
              Row(
                children: [
                  Expanded(
                    child: DdButton(
                      key: const ValueKey<String>('bettercap-discover'),
                      label: loading ? 'Cancelar' : 'Descubrir',
                      icon: loading ? Icons.close : Icons.radar_outlined,
                      dense: true,
                      onPressed: loading
                          ? cubit.cancelDiscovery
                          : ready && !state.busy
                          ? cubit.startDiscovery
                          : null,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.xs),
                  Expanded(
                    child: DdButton(
                      key: const ValueKey<String>('bettercap-hosts-refresh'),
                      label: 'Actualizar',
                      icon: Icons.refresh,
                      dense: true,
                      onPressed: ready && !loading && !state.busy
                          ? () => cubit.refreshHosts(force: true)
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DdSpacing.xs),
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
                      if (loading && state.hosts.isEmpty)
                        const DdProgress(label: 'Cargando hosts…')
                      else
                        HostList(
                          hosts: state.hosts,
                          onDetails: onOpenDetail,
                          emptySubtitle: ready
                              ? 'Pulsa Descubrir para buscar hosts'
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
