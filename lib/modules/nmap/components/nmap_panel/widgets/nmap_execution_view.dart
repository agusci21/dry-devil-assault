import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_console_view.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_result_screen.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

/// Live execution screen: status and console in a single compact header, and
/// the dedicated results screen once nmap finishes.
final class NmapExecutionView extends StatelessWidget {
  const NmapExecutionView({
    super.key,
    required this.cubit,
    this.onAuditVulnerabilities,
  });

  final NmapCubit cubit;
  final ValueChanged<NmapHost>? onAuditVulnerabilities;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NmapCubit, NmapState>(
      bloc: cubit,
      buildWhen: (previous, current) =>
          previous.view != current.view ||
          previous.resultPane != current.resultPane ||
          previous.report != current.report ||
          previous.phase != current.phase ||
          previous.historySaved != current.historySaved ||
          previous.historyError != current.historyError ||
          previous.selectedHostIndex != current.selectedHostIndex ||
          previous.hostDetailOpen != current.hostDetailOpen,
      builder: (context, state) {
        if (state.view == NmapResultView.results && state.report != null) {
          return NmapResultScreen(
            report: state.report!,
            title: state.config.targets.isEmpty
                ? 'Descubrimientos'
                : state.config.targets,
            subtitle: _resultSubtitle(state),
            saved: state.historySaved,
            warning: state.historyError,
            onBack: cubit.showConsole,
            showTopBar: false,
            pane: state.resultPane,
            onPaneChanged: cubit.setResultPane,
            selectedIndex: state.selectedHostIndex,
            onSelectedIndexChanged: cubit.selectHost,
            detailOpen: state.hostDetailOpen,
            onDetailOpenChanged: cubit.setHostDetailOpen,
            onRescanHost: cubit.rescanHost,
            onRunSuggestion: cubit.applySuggestion,
            onAuditVulnerabilities: onAuditVulnerabilities,
          );
        }
        return _ConsolePane(cubit: cubit);
      },
    );
  }

  String _resultSubtitle(NmapState state) {
    final duration = state.elapsed == null
        ? '—'
        : Format.uptime(state.elapsed!.inSeconds);
    final outcome = switch (state.outcome) {
      NmapRunOutcome.failed => 'Falló',
      NmapRunOutcome.cancelled => 'Detenido',
      NmapRunOutcome.timedOut => 'Sin actividad',
      _ => 'Completado',
    };
    return '$outcome · $duration';
  }
}

class _ConsolePane extends StatelessWidget {
  const _ConsolePane({required this.cubit});

  final NmapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NmapCubit, NmapState>(
      bloc: cubit,
      buildWhen: (previous, current) =>
          previous.phase != current.phase ||
          previous.outcome != current.outcome ||
          previous.exitCode != current.exitCode ||
          previous.elapsed != current.elapsed ||
          previous.reportLoading != current.reportLoading ||
          previous.reportError != current.reportError ||
          previous.lines.length != current.lines.length ||
          previous.lines != current.lines ||
          previous.truncated != current.truncated ||
          previous.config.inactivityTimeout != current.config.inactivityTimeout,
      builder: (context, state) {
        final (color, label, detail) = _status(state);
        final controlSize = DdLayout.isCompact(context) ? 40.0 : 48.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.reportError != null) ...[
              DdAlert(message: state.reportError!),
              const SizedBox(height: DdSpacing.sm),
            ],
            if (state.phase == NmapPhase.finished &&
                state.outcome == NmapRunOutcome.timedOut) ...[
              DdAlert(
                message:
                    'Sin actividad durante '
                    '${Format.uptime(state.config.inactivityTimeout.inSeconds)}. '
                    'Se abortó el escaneo y se conserva el reporte parcial.',
              ),
              const SizedBox(height: DdSpacing.sm),
            ],
            Expanded(
              child: NmapConsoleView(
                lines: state.lines,
                truncated: state.truncated,
                statusLabel: label,
                statusDetail: detail,
                statusColor: color,
                statusLoading: state.reportLoading,
                headerActions: [
                  if (state.phase == NmapPhase.running)
                    Semantics(
                      button: true,
                      label: 'Detener escaneo',
                      child: DdIconButton(
                        icon: Icons.stop,
                        size: controlSize,
                        danger: true,
                        onPressed: cubit.stop,
                      ),
                    ),
                  if (state.phase == NmapPhase.finished) ...[
                    Semantics(
                      button: true,
                      label: 'Editar escaneo',
                      child: DdIconButton(
                        icon: Icons.edit_outlined,
                        size: controlSize,
                        onPressed: cubit.edit,
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Nuevo escaneo',
                      child: DdIconButton(
                        icon: Icons.add,
                        size: controlSize,
                        onPressed: cubit.newScan,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  (Color, String, String) _status(NmapState state) {
    final (color, label) = switch ((state.phase, state.outcome)) {
      (NmapPhase.running, _) => (AppColors.info, 'Ejecutando…'),
      (_, NmapRunOutcome.completed) => (AppColors.success, 'Completado'),
      (_, NmapRunOutcome.cancelled) => (AppColors.warning, 'Detenido'),
      (_, NmapRunOutcome.timedOut) => (AppColors.warning, 'Sin actividad'),
      (_, NmapRunOutcome.failed) => (
        AppColors.danger,
        state.exitCode == null
            ? 'Falló al iniciar'
            : 'Falló (código ${state.exitCode})',
      ),
      _ => (AppColors.textSecondary, 'Sin estado'),
    };
    final elapsed = state.elapsed;
    final duration = elapsed == null ? '—' : Format.uptime(elapsed.inSeconds);
    final detail = state.reportLoading
        ? 'Procesando descubrimientos…'
        : duration;
    return (color, label, detail);
  }
}
