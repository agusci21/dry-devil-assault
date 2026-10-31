import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/host_detail_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/hosts_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Componente contenedor del módulo Bettercap.
///
/// Por ahora la UI expone deliberadamente solo la lista de hosts y su detalle.
/// El motor se controla desde la cabecera; el resto de vistas del módulo sigue
/// existiendo en la capa de dominio pero no se enruta desde esta pantalla.
final class BettercapPanel extends StatefulWidget {
  const BettercapPanel({
    super.key,
    this.cubit,
    this.ownsCubit = true,
    this.onTogglePanel,
    this.onPowerOff,
  });

  final BettercapCubit? cubit;

  /// Si el panel debe cerrar el cubit al desmontarse.
  final bool ownsCubit;

  /// Abre o cierra el menú lateral de navegación de la app.
  final VoidCallback? onTogglePanel;

  /// Apaga la aplicación.
  final VoidCallback? onPowerOff;

  @override
  State<BettercapPanel> createState() => _BettercapPanelState();
}

class _BettercapPanelState extends State<BettercapPanel> {
  late final BettercapCubit _cubit =
      widget.cubit ?? IoCManager.get<BettercapCubit>();

  BettercapHost? _detailHost;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_cubit.initialize());
    });
  }

  @override
  void dispose() {
    if (widget.ownsCubit) unawaited(_cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: _cubit,
      buildWhen: _buildWhen,
      builder: (context, state) {
        return Container(
          key: const ValueKey<String>('bettercap-panel'),
          color: AppColors.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BettercapHeader(
                state: state,
                onEngineToggle: _toggleEngine,
                onTogglePanel: widget.onTogglePanel,
                onPowerOff: widget.onPowerOff,
              ),
              const DdDivider(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(DdSpacing.sm),
                  child: _content(state),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Evita rebuilds por eventos del buffer que no cambian la lista visible.
  bool _buildWhen(BettercapState previous, BettercapState current) {
    return (
          previous.enginePhase,
          previous.hostsRevision,
          previous.hosts.length,
          previous.hostsLoading,
          previous.hostsError,
          previous.error,
          previous.busy,
        ) !=
        (
          current.enginePhase,
          current.hostsRevision,
          current.hosts.length,
          current.hostsLoading,
          current.hostsError,
          current.error,
          current.busy,
        );
  }

  Widget _content(BettercapState state) {
    final host = _detailHost;
    if (host != null) {
      return BettercapHostDetailView(host: host, onBack: _closeHostDetail);
    }
    return BettercapHostsView(cubit: _cubit, onOpenDetail: _openHostDetail);
  }

  void _openHostDetail(BettercapHost host) {
    setState(() => _detailHost = host);
  }

  void _closeHostDetail() {
    setState(() => _detailHost = null);
  }

  /// Inicia o detiene el motor desde la cabecera.
  void _toggleEngine() {
    final state = _cubit.state;
    if (_engineActive(state)) {
      unawaited(_cubit.stopAll());
    } else {
      unawaited(_cubit.startEngine());
    }
  }
}

/// Cabecera compacta: título, contador de hosts y control del motor.
class _BettercapHeader extends StatelessWidget {
  const _BettercapHeader({
    required this.state,
    required this.onEngineToggle,
    this.onTogglePanel,
    this.onPowerOff,
  });

  final BettercapState state;
  final VoidCallback onEngineToggle;
  final VoidCallback? onTogglePanel;
  final VoidCallback? onPowerOff;

  @override
  Widget build(BuildContext context) {
    final engineActive = _engineActive(state);
    final engineBusy =
        state.busy ||
        state.enginePhase == BettercapEnginePhase.starting ||
        state.enginePhase == BettercapEnginePhase.stopping;

    return SizedBox(
      height: 56,
      child: Row(
        children: [
          if (onTogglePanel != null) ...[
            Semantics(
              button: true,
              label: 'Abrir menú de navegación',
              child: DdIconButton(
                key: const ValueKey<String>('bettercap-app-menu'),
                icon: Icons.menu,
                size: 40,
                onPressed: onTogglePanel,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(
                left: DdSpacing.sm,
                right: DdSpacing.xs,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const DdText(
                    'Bettercap',
                    variant: DdTextVariant.heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  DdText(
                    'Hosts (${state.hosts.length}) · ${state.enginePhase.label}',
                    key: const ValueKey<String>('bettercap-header-status'),
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
          Semantics(
            button: true,
            label: engineActive ? 'Detener motor' : 'Iniciar motor',
            child: DdIconButton(
              key: const ValueKey<String>('bettercap-engine-toggle'),
              icon: engineActive
                  ? Icons.stop_circle_outlined
                  : Icons.play_arrow,
              size: 40,
              danger: engineActive,
              onPressed: engineBusy ? null : onEngineToggle,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          if (onPowerOff != null) ...[
            Semantics(
              button: true,
              label: 'Apagar',
              child: DdIconButton(
                key: const ValueKey<String>('bettercap-power-off'),
                icon: Icons.power_settings_new,
                size: 40,
                danger: true,
                onPressed: onPowerOff,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
        ],
      ),
    );
  }
}

/// Indica si hay un motor vivo o en transición para los controles de cabecera.
bool _engineActive(BettercapState state) {
  final phase = state.enginePhase;
  return state.engine != null ||
      phase == BettercapEnginePhase.ready ||
      phase == BettercapEnginePhase.running ||
      phase == BettercapEnginePhase.degraded ||
      phase == BettercapEnginePhase.starting ||
      phase == BettercapEnginePhase.stopping;
}
