import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_speed_dial.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_cubit.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_state.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/views/router_audit_run_view.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/views/router_audit_view.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/widgets/router_audit_step_tabs.dart';

/// Módulo independiente de auditoría del panel del router.
final class RouterAuditPanel extends StatefulWidget {
  const RouterAuditPanel({
    super.key,
    this.cubit,
    this.ownsCubit = true,
    this.onTogglePanel,
    this.onPowerOff,
  });

  final RouterAuditCubit? cubit;
  final bool ownsCubit;
  final VoidCallback? onTogglePanel;
  final VoidCallback? onPowerOff;

  @override
  State<RouterAuditPanel> createState() => _RouterAuditPanelState();
}

class _RouterAuditPanelState extends State<RouterAuditPanel> {
  late final RouterAuditCubit _cubit =
      widget.cubit ?? IoCManager.get<RouterAuditCubit>();
  final ValueNotifier<bool> _speedDialOpen = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_cubit.initialize());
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
    return BlocBuilder<RouterAuditCubit, RouterAuditState>(
      bloc: _cubit,
      builder: (context, state) {
        return Container(
          key: const ValueKey<String>('router-audit-panel'),
          color: AppColors.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    if (widget.onTogglePanel != null) ...[
                      Semantics(
                        button: true,
                        label: 'Abrir menú de navegación',
                        child: DdIconButton(
                          key: const ValueKey<String>('router-app-menu'),
                          icon: Icons.menu,
                          size: 40,
                          onPressed: widget.onTogglePanel,
                        ),
                      ),
                      const SizedBox(width: DdSpacing.xs),
                    ],
                    if (state.started) ...[
                      Semantics(
                        button: true,
                        label: 'Volver a configuración',
                        child: DdIconButton(
                          key: const ValueKey<String>('router-audit-back'),
                          icon: Icons.arrow_back,
                          size: 40,
                          onPressed: state.running ? null : _cubit.resetRun,
                        ),
                      ),
                      const SizedBox(width: DdSpacing.xs),
                    ],
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: DdSpacing.xs,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const DdText(
                              'Auditoría de router',
                              variant: DdTextVariant.heading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            DdText(
                              _subtitle(state),
                              key: const ValueKey<String>(
                                'router-audit-status',
                              ),
                              variant: DdTextVariant.caption,
                              color: AppColors.textSecondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!state.started)
                      Semantics(
                        button: true,
                        label: 'Iniciar auditoría',
                        child: DdIconButton(
                          key: const ValueKey<String>('router-audit-start'),
                          icon: state.running
                              ? Icons.hourglass_top
                              : Icons.play_arrow,
                          size: 40,
                          onPressed: state.canStart
                              ? () => unawaited(_cubit.start())
                              : null,
                        ),
                      ),
                    if (widget.onPowerOff != null) ...[
                      const SizedBox(width: DdSpacing.xs),
                      DdSpeedDial(
                        size: 40,
                        openCloseDial: _speedDialOpen,
                        actions: [
                          DdSpeedDialAction(
                            icon: Icons.power_settings_new,
                            label: 'Apagar',
                            danger: true,
                            onPressed: widget.onPowerOff,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (state.steps.isNotEmpty) ...[
                Container(
                  color: AppColors.surface,
                  padding: const EdgeInsets.symmetric(horizontal: DdSpacing.xs),
                  child: RouterAuditStepTabs(
                    steps: state.steps,
                    activeIndex: state.activeStepIndex,
                    onSelected: _cubit.selectStep,
                  ),
                ),
                const DdDivider(),
              ] else
                const DdDivider(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(DdSpacing.sm),
                  child: state.steps.isEmpty
                      ? RouterAuditView(cubit: _cubit)
                      : RouterAuditRunView(cubit: _cubit),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _subtitle(RouterAuditState state) {
    if (state.running) {
      final step = state.runningStep ?? state.activeStep;
      return step == null ? 'Auditando…' : 'Escaneando con ${step.tool.label}…';
    }
    if (state.finished) return 'Finalizada · ${state.steps.length} pasos';
    if (state.loadingTools) return 'Detectando herramientas…';
    if (state.loadingGateway) return 'Detectando gateway…';
    return state.gateway ?? 'Sin gateway detectado';
  }
}
