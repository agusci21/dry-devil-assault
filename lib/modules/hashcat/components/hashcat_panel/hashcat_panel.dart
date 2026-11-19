import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/hashes_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/jobs_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/run_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/wizard_body.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_panel_view.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

/// Hashcat feature component.
///
/// Renders the active panel view (wizard, hashes or saved jobs). The capture
/// context, the view switcher and the WiFi shortcut live in the shell appbar,
/// so this body only owns the scrollable content.
final class HashcatPanel extends StatefulWidget {
  const HashcatPanel({super.key, this.cubit, this.message, this.onShareJob});

  /// Handshake feedback to surface above the content, if any.
  final String? message;

  /// Opens the given saved job in the sharing feature, if wired by the shell.
  final ValueChanged<String>? onShareJob;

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
        final message = widget.message;
        return DdScrollArea(
          key: ValueKey<String>(
            'hashcat-${state.step.name}-${state.phase.name}-${state.view.name}',
          ),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message != null && message.isNotEmpty) ...[
                DdAlert(message: message),
                const SizedBox(height: DdSpacing.sm),
              ],
              switch (state.view) {
                HashcatPanelView.wizard => _content(state),
                HashcatPanelView.hashes => HashesView(
                  state: state,
                  cubit: _cubit,
                ),
                HashcatPanelView.jobs => JobsView(
                  state: state,
                  cubit: _cubit,
                  onShare: widget.onShareJob,
                ),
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
        WizardBody(state: state, cubit: _cubit),
      ],
    );
  }
}
