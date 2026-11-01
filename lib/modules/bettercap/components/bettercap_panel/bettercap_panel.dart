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
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/attack_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/hosts_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

/// Componente contenedor del módulo Bettercap.
///
/// Expone dos pantallas: detección de hosts y selección/ejecución de ataques.
/// El motor se controla desde la cabecera. El antiguo asistente de plan quedó
/// deprecado; Sesión, Eventos e Historial siguen en el dominio sin ruta.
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

  /// Alterna entre detección de hosts y selección de ataques.
  bool _attackVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _cubit.initialize();
      if (!mounted) return;
      await _cubit.refreshOperatorSettings();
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
                attackVisible: _attackVisible,
                canOpenAttack: state.effectiveTargetCount > 0,
                onAttackToggle: () =>
                    setState(() => _attackVisible = !_attackVisible),
                onEngineToggle: _toggleEngine,
                onStartAttack: _startAttack,
                onStopAttack: _stopAttack,
                onSelectAllTargets: _cubit.selectAllTargets,
                onClearTargets: _cubit.deselectAllTargets,
                onTogglePanel: widget.onTogglePanel,
                onPowerOff: widget.onPowerOff,
              ),
              const DdDivider(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(DdSpacing.sm),
                  child: _attackVisible
                      ? BettercapAttackView(cubit: _cubit)
                      : BettercapHostsView(cubit: _cubit),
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
          previous.planPhase,
          previous.allTargets,
          previous.draft.techniques.isNotEmpty,
          previous.effectiveTargetCount,
          previous.hostsRevision,
          previous.hosts.length,
          previous.hostsLoading,
          previous.hostsError,
          previous.error,
          previous.busy,
        ) !=
        (
          current.enginePhase,
          current.planPhase,
          current.allTargets,
          current.draft.techniques.isNotEmpty,
          current.effectiveTargetCount,
          current.hostsRevision,
          current.hosts.length,
          current.hostsLoading,
          current.hostsError,
          current.error,
          current.busy,
        );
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

  /// Inicia el ataque actual desde el chevron `>` de la cabecera.
  void _startAttack() {
    unawaited(_cubit.startPlan());
  }

  /// Detiene el ataque en curso desde la cabecera.
  void _stopAttack() {
    unawaited(_cubit.stopPlan());
  }
}

/// Cabecera compacta: título, contador de hosts y control del motor.
class _BettercapHeader extends StatelessWidget {
  const _BettercapHeader({
    required this.state,
    required this.attackVisible,
    required this.canOpenAttack,
    required this.onAttackToggle,
    required this.onEngineToggle,
    required this.onStartAttack,
    required this.onStopAttack,
    required this.onSelectAllTargets,
    required this.onClearTargets,
    this.onTogglePanel,
    this.onPowerOff,
  });

  final BettercapState state;
  final bool attackVisible;
  final bool canOpenAttack;
  final VoidCallback onAttackToggle;
  final VoidCallback onEngineToggle;
  final VoidCallback onStartAttack;
  final VoidCallback onStopAttack;
  final VoidCallback onSelectAllTargets;
  final VoidCallback onClearTargets;
  final VoidCallback? onTogglePanel;
  final VoidCallback? onPowerOff;

  @override
  Widget build(BuildContext context) {
    final engineActive = _engineActive(state);
    final engineBusy =
        state.busy ||
        state.enginePhase == BettercapEnginePhase.starting ||
        state.enginePhase == BettercapEnginePhase.stopping;
    final planActive =
        state.planPhase == BettercapPlanPhase.starting ||
        state.planPhase == BettercapPlanPhase.running ||
        state.planPhase == BettercapPlanPhase.stopping;
    final canStartAttack =
        state.draft.techniques.isNotEmpty && !state.busy && !planActive;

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
          Semantics(
            button: true,
            label: attackVisible ? 'Volver a hosts' : 'Pantalla anterior',
            child: DdIconButton(
              key: const ValueKey<String>('bettercap-header-prev'),
              icon: Icons.chevron_left,
              size: 40,
              onPressed: attackVisible ? onAttackToggle : null,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: DdSpacing.xs),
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
                    attackVisible
                        ? 'Ataques · ${state.planPhase.label}'
                        : 'Hosts (${state.hosts.length}) · '
                              '${state.enginePhase.label}',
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
          const SizedBox(width: DdSpacing.xs),
          Semantics(
            button: true,
            label: attackVisible
                ? (planActive ? 'Ataque en curso' : 'Iniciar ataque')
                : 'Elegir ataque',
            child: DdIconButton(
              key: const ValueKey<String>('bettercap-header-next'),
              icon: Icons.chevron_right,
              size: 40,
              onPressed: attackVisible
                  ? (canStartAttack ? onStartAttack : null)
                  : (canOpenAttack ? onAttackToggle : null),
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          if (attackVisible && planActive) ...[
            Semantics(
              button: true,
              label: 'Detener ataque',
              child: DdIconButton(
                key: const ValueKey<String>('bettercap-stop-attack'),
                icon: Icons.stop_circle_outlined,
                size: 40,
                danger: true,
                onPressed: state.busy ? null : onStopAttack,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
          if (!attackVisible) ...[
            Semantics(
              button: true,
              label: 'Seleccionar todos los objetivos',
              child: DdIconButton(
                key: const ValueKey<String>('bettercap-select-all-targets'),
                icon: Icons.select_all,
                size: 40,
                onPressed: state.hosts.isNotEmpty && !state.selectsAllTargets
                    ? onSelectAllTargets
                    : null,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Semantics(
              button: true,
              label: 'Quitar todos los objetivos',
              child: DdIconButton(
                key: const ValueKey<String>('bettercap-clear-targets'),
                icon: Icons.delete_outline,
                size: 40,
                danger: true,
                onPressed:
                    state.hosts.isNotEmpty &&
                        (state.selectsAllTargets || state.targetMacs.isNotEmpty)
                    ? onClearTargets
                    : null,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
          ],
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
