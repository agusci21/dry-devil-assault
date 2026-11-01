import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_speed_dial.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/attack_options_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/attack_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/grouped_events_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/hosts_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/running_attack_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

/// Pantallas del panel Bettercap.
///
/// `hosts` y `attack` conservan exactamente el comportamiento anterior. Las
/// pantallas `running` y `events` son nuevas y sólo se alcanzan por el speed
/// dial o navegación, sin alterar la creación de ataques.
enum _PanelScreen { hosts, attack, options, running, events }

/// Componente contenedor del módulo Bettercap.
///
/// Expone detección de hosts, creación de ataques y, como pantallas separadas,
/// ataque en curso y eventos agrupados. El motor se controla desde la cabecera.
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

  /// Pantalla visible. Arranca en hosts como antes.
  _PanelScreen _screen = _PanelScreen.hosts;

  /// Estado abierto/cerrado del speed dial de navegación.
  final ValueNotifier<bool> _speedDialOpen = ValueNotifier<bool>(false);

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
    _speedDialOpen.dispose();
    if (widget.ownsCubit) unawaited(_cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: _cubit,
      buildWhen: _buildWhen,
      builder: (context, state) {
        final planActive =
            state.planPhase == BettercapPlanPhase.starting ||
            state.planPhase == BettercapPlanPhase.running ||
            state.planPhase == BettercapPlanPhase.stopping;
        final canStartAttack =
            state.draft.techniques.isNotEmpty && !state.busy && !planActive;
        final canOpenAttack = state.effectiveTargetCount > 0;

        return Container(
          key: const ValueKey<String>('bettercap-panel'),
          color: AppColors.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BettercapHeader(
                state: state,
                screen: _screen,
                canOpenAttack: canOpenAttack,
                canStartAttack: canStartAttack,
                planActive: planActive,
                speedDialOpen: _speedDialOpen,
                onPrevious: _goPrevious,
                onNext: _goNext,
                onSelectScreen: _goTo,
                onEngineToggle: _toggleEngine,
                onStartAttack: () => unawaited(_startAttack()),
                onStopAttack: _stopAttack,
                onApplyTargets: () => unawaited(_cubit.applyTargetChanges()),
                onRestartAttack: () => unawaited(_cubit.startPlan()),
                canApplyTargets:
                    state.isAttackActive &&
                    !state.busy &&
                    state.targetsChangedFromPlan,
                canRestartAttack:
                    state.isEngineReady &&
                    state.draft.techniques.isNotEmpty &&
                    !state.busy,
                onSelectAllTargets: _cubit.selectAllTargets,
                onClearTargets: _cubit.deselectAllTargets,
                onTogglePanel: widget.onTogglePanel,
                onPowerOff: widget.onPowerOff,
              ),
              const DdDivider(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(DdSpacing.sm),
                  child: switch (_screen) {
                    _PanelScreen.hosts => BettercapHostsView(cubit: _cubit),
                    _PanelScreen.attack => BettercapAttackView(cubit: _cubit),
                    _PanelScreen.options => BettercapAttackOptionsView(
                      cubit: _cubit,
                    ),
                    _PanelScreen.running => BettercapRunningAttackView(
                      cubit: _cubit,
                    ),
                    _PanelScreen.events => BettercapGroupedEventsView(
                      cubit: _cubit,
                    ),
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Evita rebuilds por eventos cuando la pantalla no los muestra.
  bool _buildWhen(BettercapState previous, BettercapState current) {
    final showEvents = _screen == _PanelScreen.events;
    final showRunning = _screen == _PanelScreen.running;

    return (
          previous.enginePhase,
          previous.planPhase,
          previous.plan?.id,
          previous.plan?.targets.length,
          previous.allTargets,
          previous.targetMacs,
          previous.draft.techniques.isNotEmpty,
          previous.draft.durationMinutes,
          previous.effectiveTargetCount,
          previous.hostsRevision,
          previous.hosts.length,
          previous.hostsLoading,
          previous.hostsError,
          previous.error,
          previous.busy,
          showRunning ? previous.elapsedSeconds : 0,
          showRunning ? previous.receivedEvents : 0,
          showRunning ? previous.execution?.runningModules.join(',') : null,
          showEvents ? previous.eventsRevision : 0,
        ) !=
        (
          current.enginePhase,
          current.planPhase,
          current.plan?.id,
          current.plan?.targets.length,
          current.allTargets,
          current.targetMacs,
          current.draft.techniques.isNotEmpty,
          current.draft.durationMinutes,
          current.effectiveTargetCount,
          current.hostsRevision,
          current.hosts.length,
          current.hostsLoading,
          current.hostsError,
          current.error,
          current.busy,
          showRunning ? current.elapsedSeconds : 0,
          showRunning ? current.receivedEvents : 0,
          showRunning ? current.execution?.runningModules.join(',') : null,
          showEvents ? current.eventsRevision : 0,
        );
  }

  /// Vuelve a la pantalla anterior; desde las nuevas pantallas, a Ataque.
  void _goPrevious() {
    setState(() {
      _screen = _screen == _PanelScreen.attack
          ? _PanelScreen.hosts
          : _PanelScreen.attack;
    });
  }

  /// Avanza: Hosts → Ataque → Opciones → ejecución.
  void _goNext() {
    final state = _cubit.state;
    switch (_screen) {
      case _PanelScreen.hosts:
        if (state.effectiveTargetCount > 0) {
          setState(() => _screen = _PanelScreen.attack);
        }
      case _PanelScreen.attack:
        if (state.draft.techniques.isNotEmpty &&
            !state.busy &&
            !state.isAttackActive) {
          setState(() => _screen = _PanelScreen.options);
        }
      case _PanelScreen.options:
        unawaited(_startAttack());
      case _PanelScreen.running:
      case _PanelScreen.events:
        break;
    }
  }

  /// Cambia de pantalla desde el speed dial.
  void _goTo(_PanelScreen screen) {
    _speedDialOpen.value = false;
    if (_screen == screen) return;
    setState(() => _screen = screen);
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

  /// Lanza el ataque y, si arrancó, muestra la pantalla «En curso».
  ///
  /// La creación no cambia: seguirá siendo el punto de partida y se puede
  /// volver a ella con el chevron o el speed dial.
  Future<void> _startAttack() async {
    await _cubit.startPlan();
    if (!mounted) return;
    if (_cubit.state.planPhase == BettercapPlanPhase.running) {
      setState(() => _screen = _PanelScreen.running);
    }
  }

  /// Detiene el ataque en curso desde la cabecera.
  void _stopAttack() {
    unawaited(_cubit.stopPlan());
  }
}

/// Cabecera compacta: título, navegación, motor y speed dial.
class _BettercapHeader extends StatelessWidget {
  const _BettercapHeader({
    required this.state,
    required this.screen,
    required this.canOpenAttack,
    required this.canStartAttack,
    required this.planActive,
    required this.speedDialOpen,
    required this.onPrevious,
    required this.onNext,
    required this.onSelectScreen,
    required this.onEngineToggle,
    required this.onStartAttack,
    required this.onStopAttack,
    required this.onApplyTargets,
    required this.onRestartAttack,
    required this.canApplyTargets,
    required this.canRestartAttack,
    required this.onSelectAllTargets,
    required this.onClearTargets,
    this.onTogglePanel,
    this.onPowerOff,
  });

  final BettercapState state;
  final _PanelScreen screen;
  final bool canOpenAttack;
  final bool canStartAttack;
  final bool planActive;
  final ValueNotifier<bool> speedDialOpen;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<_PanelScreen> onSelectScreen;
  final VoidCallback onEngineToggle;
  final VoidCallback onStartAttack;
  final VoidCallback onStopAttack;
  final VoidCallback onApplyTargets;
  final VoidCallback onRestartAttack;
  final bool canApplyTargets;
  final bool canRestartAttack;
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
    final isHosts = screen == _PanelScreen.hosts;
    final isAttack = screen == _PanelScreen.attack;
    final isOptions = screen == _PanelScreen.options;
    final canGoPrevious = screen != _PanelScreen.hosts;
    final canGoNext = switch (screen) {
      _PanelScreen.hosts => canOpenAttack,
      _PanelScreen.attack =>
        state.draft.techniques.isNotEmpty && !state.busy && !planActive,
      _PanelScreen.options => canStartAttack,
      _PanelScreen.running || _PanelScreen.events => false,
    };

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
            label: isAttack
                ? 'Volver a hosts'
                : isHosts
                ? 'Pantalla anterior'
                : 'Volver a ataque',
            child: DdIconButton(
              key: const ValueKey<String>('bettercap-header-prev'),
              icon: Icons.chevron_left,
              size: 40,
              onPressed: canGoPrevious ? onPrevious : null,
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
                    _subtitle(),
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
            label: isHosts
                ? 'Elegir ataque'
                : isAttack
                ? 'Configurar ataque'
                : isOptions
                ? (planActive ? 'Ataque en curso' : 'Iniciar ataque')
                : 'Pantalla siguiente',
            child: DdIconButton(
              key: const ValueKey<String>('bettercap-header-next'),
              icon: Icons.chevron_right,
              size: 40,
              onPressed: canGoNext ? onNext : null,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          if (screen == _PanelScreen.running) ...[
            if (state.isAttackActive) ...[
              Semantics(
                button: true,
                label: 'Aplicar cambios a los objetivos',
                child: DdIconButton(
                  key: const ValueKey<String>('bettercap-apply-targets'),
                  icon: Icons.save,
                  size: 40,
                  onPressed: canApplyTargets ? onApplyTargets : null,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Semantics(
                button: true,
                label: 'Detener ataque',
                child: DdIconButton(
                  key: const ValueKey<String>('bettercap-running-stop'),
                  icon: Icons.stop_circle_outlined,
                  size: 40,
                  danger: true,
                  onPressed: state.busy ? null : onStopAttack,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
            ] else if (state.plan != null) ...[
              Semantics(
                button: true,
                label: 'Reiniciar ataque',
                child: DdIconButton(
                  key: const ValueKey<String>('bettercap-running-restart'),
                  icon: Icons.replay,
                  size: 40,
                  onPressed: canRestartAttack ? onRestartAttack : null,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
            ],
          ],
          if (isAttack && planActive) ...[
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
          if (isHosts) ...[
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
          DdSpeedDial(
            key: const ValueKey<String>('bettercap-navigation-dial'),
            size: 40,
            openCloseDial: speedDialOpen,
            actions: [
              DdSpeedDialAction(
                icon: Icons.lan_outlined,
                label: 'Hosts',
                selected: isHosts,
                onPressed: () => _select(_PanelScreen.hosts),
              ),
              DdSpeedDialAction(
                icon: Icons.play_circle_outline,
                label: 'En curso',
                selected: screen == _PanelScreen.running,
                onPressed: () => _select(_PanelScreen.running),
              ),
              DdSpeedDialAction(
                icon: Icons.article_outlined,
                label: 'Eventos',
                selected: screen == _PanelScreen.events,
                onPressed: () => _select(_PanelScreen.events),
              ),
              if (onPowerOff != null)
                DdSpeedDialAction(
                  icon: Icons.power_settings_new,
                  label: 'Apagar',
                  danger: true,
                  onPressed: onPowerOff,
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Cierra el dial y cambia de pantalla.
  void _select(_PanelScreen target) {
    speedDialOpen.value = false;
    onSelectScreen(target);
  }

  /// Subtítulo contextual de cada pantalla.
  String _subtitle() {
    return switch (screen) {
      _PanelScreen.hosts =>
        'Hosts (${state.hosts.length}) · ${state.enginePhase.label}',
      _PanelScreen.attack => 'Ataques · ${state.planPhase.label}',
      _PanelScreen.options =>
        'Opciones · ${_durationLabel(state.draft.durationMinutes)}',
      _PanelScreen.running =>
        '${state.planPhase.label} · ${state.timeLabel ?? '—'}',
      _PanelScreen.events => 'Eventos (${state.receivedEvents})',
    };
  }
}

/// Etiqueta legible de la duración configurada.
String _durationLabel(int minutes) {
  if (minutes <= 0) return 'Sin límite';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours h' : '$hours h $rest min';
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
