import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/hashes_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/jobs_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/run_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/wizard_body.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/wizard_header.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

/// Panel-level views reachable from the capture header.
enum _PanelView { wizard, hashes, jobs }

/// Hashcat feature component.
///
/// Shows the capture context that opened the feature and drives the touch-only
/// wizard. Execution and saved jobs are separate views switched from here so
/// the panel can grow without changing the shell integration.
final class HashcatPanel extends StatefulWidget {
  const HashcatPanel({
    super.key,
    this.data,
    this.onReconnect,
    this.monitorMode = false,
    this.message,
    this.cubit,
  });

  final HashcatLaunchData? data;
  final VoidCallback? onReconnect;
  final bool monitorMode;
  final String? message;

  /// Optional injected cubit. When omitted the panel resolves it from the IoC
  /// container and owns (closes) it on dispose.
  final HashcatCubit? cubit;

  @override
  State<HashcatPanel> createState() => _HashcatPanelState();
}

class _HashcatPanelState extends State<HashcatPanel> {
  late final HashcatCubit _cubit =
      widget.cubit ?? IoCManager.get<HashcatCubit>();
  late final bool _ownsCubit = widget.cubit == null;
  _PanelView _view = _PanelView.wizard;

  @override
  void initState() {
    super.initState();
    _cubit.load();
  }

  @override
  void dispose() {
    if (_ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HashcatCubit, HashcatState>(
      bloc: _cubit,
      builder: (context, state) {
        return DdScrollArea(
          key: ValueKey<String>(
            'hashcat-${state.step.name}-${state.phase.name}-${_view.name}',
          ),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CaptureHeader(
                state: state,
                data: widget.data,
                message: widget.message,
                monitorMode: widget.monitorMode,
                onReconnect: widget.onReconnect,
                view: _view,
                onSelectView: (view) => setState(() => _view = view),
              ),
              const SizedBox(height: DdSpacing.sm),
              switch (_view) {
                _PanelView.wizard => _content(state),
                _PanelView.hashes => HashesView(state: state, cubit: _cubit),
                _PanelView.jobs => JobsView(state: state, cubit: _cubit),
              },
            ],
          ),
        );
      },
    );
  }

  Widget _content(HashcatState state) {
    final showRun = switch (state.phase) {
      HashcatPhase.starting ||
      HashcatPhase.running ||
      HashcatPhase.paused ||
      HashcatPhase.finished => true,
      HashcatPhase.failed => state.job != null,
      HashcatPhase.idle || HashcatPhase.loading => false,
    };
    if (showRun) return RunView(state: state, cubit: _cubit);

    if (state.phase == HashcatPhase.loading && state.draftConfig == null) {
      return const DdProgress(label: 'Cargando hashcat…');
    }

    final blockers = state.step == HashcatWizardStep.review
        ? state.startBlockers
        : const <String>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.error != null && state.job == null) ...[
          DdAlert(message: state.error!.message, onRetry: _cubit.retry),
          const SizedBox(height: DdSpacing.sm),
        ],
        for (final blocker in blockers) ...[
          DdAlert(message: blocker),
          const SizedBox(height: DdSpacing.xs),
        ],
        WizardHeader(state: state, cubit: _cubit),
        const SizedBox(height: DdSpacing.sm),
        WizardBody(state: state, cubit: _cubit),
      ],
    );
  }
}

/// Capture context plus the panel-level actions.
final class _CaptureHeader extends StatelessWidget {
  const _CaptureHeader({
    required this.state,
    required this.data,
    required this.message,
    required this.monitorMode,
    required this.onReconnect,
    required this.view,
    required this.onSelectView,
  });

  final HashcatState state;
  final HashcatLaunchData? data;
  final String? message;
  final bool monitorMode;
  final VoidCallback? onReconnect;
  final _PanelView view;
  final ValueChanged<_PanelView> onSelectView;

  @override
  Widget build(BuildContext context) {
    final selected = state.selectedHash;
    final target = data?.targetLabel ?? selected?.label;
    final hashCount = data?.hashCount ?? selected?.hashCount;
    final networkCount = data?.networks.length ?? selected?.networks.length;
    final hashPath = data?.hashPath ?? selected?.hashPath;

    return DdPanel(
      title: 'Hashcat',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (target != null)
            DdText(
              'Objetivo: $target',
              variant: DdTextVariant.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          if (hashCount != null) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              _captureSummary(hashCount, networkCount ?? 0),
              variant: DdTextVariant.label,
              color: AppColors.primary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (hashPath != null) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              hashPath,
              variant: DdTextVariant.mono,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (monitorMode) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdAlert(message: 'Modo monitor activo'),
          ],
          if (message != null) ...[
            const SizedBox(height: DdSpacing.sm),
            DdAlert(message: message!),
          ],
          const SizedBox(height: DdSpacing.sm),
          Row(
            children: [
              Expanded(
                child: DdButton(
                  key: const ValueKey<String>('hashcat-nav-wizard'),
                  label: 'Asistente',
                  icon: Icons.tune,
                  selected: view == _PanelView.wizard,
                  onPressed: () => onSelectView(_PanelView.wizard),
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdButton(
                  key: const ValueKey<String>('hashcat-nav-hashes'),
                  label: 'Hashes',
                  icon: Icons.visibility,
                  selected: view == _PanelView.hashes,
                  onPressed: () => onSelectView(_PanelView.hashes),
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdButton(
                  key: const ValueKey<String>('hashcat-nav-jobs'),
                  label: 'Jobs',
                  icon: Icons.work_outline,
                  selected: view == _PanelView.jobs,
                  onPressed: () => onSelectView(_PanelView.jobs),
                ),
              ),
            ],
          ),
          if (onReconnect != null) ...[
            const SizedBox(height: DdSpacing.xs),
            DdButton(
              label: monitorMode
                  ? 'Volver a modo gestionado'
                  : 'Reconectar WiFi',
              icon: monitorMode ? Icons.portable_wifi_off : Icons.wifi,
              selected: monitorMode,
              onPressed: onReconnect,
            ),
          ],
        ],
      ),
    );
  }

  static String _captureSummary(int hashes, int networks) {
    final networkLabel = networks == 1 ? '1 red' : '$networks redes';
    return '$hashes hashes · $networkLabel';
  }
}
