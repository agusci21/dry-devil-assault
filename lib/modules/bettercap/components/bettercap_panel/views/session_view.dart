import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/interface_selector.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/restore_banner.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/run_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';

/// Vista por defecto del panel Bettercap.
///
/// Todo el contenido vive en un único [DdScrollArea]. La vista no guarda estado
/// de dominio: solo el plegado local de `Últimas ejecuciones`. Las acciones se
/// delegan siempre en [BettercapCubit]; el callback de historial permite abrir
/// la vista completa sin acoplarse al enum de vistas.
final class BettercapSessionView extends StatefulWidget {
  const BettercapSessionView({
    super.key,
    required this.cubit,
    this.onOpenHistory,
  });

  final BettercapCubit cubit;
  final VoidCallback? onOpenHistory;

  @override
  State<BettercapSessionView> createState() => _BettercapSessionViewState();
}

class _BettercapSessionViewState extends State<BettercapSessionView> {
  bool _historyExpanded = false;

  BettercapCubit get _cubit => widget.cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: _cubit,
      builder: (context, state) {
        final phase = state.enginePhase;
        final ready = state.isEngineReady;
        final engineActive =
            state.engine != null ||
            phase == BettercapEnginePhase.ready ||
            phase == BettercapEnginePhase.running ||
            phase == BettercapEnginePhase.degraded;
        final interfaceLocked =
            engineActive ||
            phase == BettercapEnginePhase.starting ||
            phase == BettercapEnginePhase.stopping;
        final selectedInterface = state.effectiveInterface;
        final activeInterface = _findInterface(
          state.interfaces,
          selectedInterface,
        );
        final cidr =
            activeInterface?.cidr ?? state.engine?.cidr ?? selectedInterface;
        final recent = state.history.length <= 5
            ? state.history
            : state.history.sublist(0, 5);

        return Container(
          key: const ValueKey<String>('bettercap-view-session'),
          child: DdScrollArea(
            buttonSize: 40,
            hideControlsWhenNotScrollable: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.interfaces.isNotEmpty) ...[
                  BettercapInterfaceSelector(
                    interfaces: state.interfaces,
                    selected: selectedInterface,
                    enabled: !interfaceLocked && !state.busy,
                    onSelect: _cubit.selectInterface,
                  ),
                ],
                if (cidr != null)
                  DdInfoRow(label: 'IP/CIDR', value: cidr, mono: true),
                if (state.engine?.gatewayIpv4 != null)
                  DdInfoRow(
                    label: 'Gateway',
                    value: state.engine!.gatewayIpv4!,
                    mono: true,
                  ),
                const SizedBox(height: DdSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: DdButton(
                        key: const ValueKey<String>('bettercap-discover'),
                        label: state.hostsLoading ? 'Cancelar' : 'Descubrir',
                        icon: state.hostsLoading
                            ? Icons.close
                            : Icons.radar_outlined,
                        dense: true,
                        onPressed: state.hostsLoading
                            ? _cubit.cancelDiscovery
                            : ready && !state.busy
                            ? _cubit.startDiscovery
                            : null,
                      ),
                    ),
                    const SizedBox(width: DdSpacing.xs),
                    Expanded(
                      child: DdButton(
                        key: const ValueKey<String>(
                          'bettercap-session-refresh',
                        ),
                        label: 'Actualizar hosts',
                        icon: Icons.refresh,
                        dense: true,
                        onPressed: ready && !state.hostsLoading && !state.busy
                            ? () => _cubit.refreshHosts(force: true)
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DdSpacing.xs),
                DdText(
                  state.planLabel,
                  key: const ValueKey<String>('bettercap-session-plan-label'),
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (state.error != null) ...[
                  const SizedBox(height: DdSpacing.xs),
                  DdAlert(
                    key: const ValueKey<String>('bettercap-session-error'),
                    message: BettercapExceptionTexts.textForError(state.error!),
                  ),
                ],
                if (state.restoreWarning != null) ...[
                  const SizedBox(height: DdSpacing.xs),
                  BettercapRestoreBanner(
                    key: const ValueKey<String>(
                      'bettercap-session-restore-warning',
                    ),
                    message: state.restoreWarning!,
                  ),
                ],
                const SizedBox(height: DdSpacing.xs),
                DdButton(
                  key: const ValueKey<String>('bettercap-history-toggle'),
                  label: 'Últimas ejecuciones (${recent.length})',
                  icon: Icons.history,
                  dense: true,
                  selected: _historyExpanded,
                  onPressed: () {
                    setState(() => _historyExpanded = !_historyExpanded);
                  },
                ),
                if (_historyExpanded) ...[
                  const SizedBox(height: DdSpacing.xs),
                  if (recent.isEmpty)
                    const DdText(
                      'Sin ejecuciones registradas',
                      key: ValueKey<String>('bettercap-session-history-empty'),
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var index = 0; index < recent.length; index++) ...[
                          if (index > 0) const SizedBox(height: DdSpacing.xs),
                          BettercapRunCard(
                            key: ValueKey<String>(
                              'bettercap-run-${recent[index].id}',
                            ),
                            run: recent[index],
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: DdSpacing.xs),
                  DdButton(
                    key: const ValueKey<String>('bettercap-open-history'),
                    label: 'Ver historial',
                    icon: Icons.arrow_forward,
                    dense: true,
                    onPressed: () {
                      final callback = widget.onOpenHistory;
                      if (callback != null) {
                        callback();
                        return;
                      }
                      _cubit.loadHistory();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Busca una interfaz por nombre sin romper si la lista cambió.
BettercapInterface? _findInterface(
  List<BettercapInterface> interfaces,
  String? name,
) {
  if (name == null) return null;
  for (final interface in interfaces) {
    if (interface.name == name) return interface;
  }
  return null;
}
