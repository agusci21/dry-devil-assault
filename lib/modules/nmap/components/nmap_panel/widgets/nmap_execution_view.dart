import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_console_view.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_result_screen.dart';

/// Live execution screen: status, console and the dedicated results screen.
final class NmapExecutionView extends StatelessWidget {
  const NmapExecutionView({super.key, required this.cubit});

  final NmapCubit cubit;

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
          previous.historyError != current.historyError,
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
            onRescanHost: cubit.rescanHost,
            onRunSuggestion: cubit.applySuggestion,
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
    final outcome = state.outcome == NmapRunOutcome.failed
        ? 'Falló'
        : 'Completado';
    return '$outcome · $duration';
  }
}

class _ConsolePane extends StatelessWidget {
  const _ConsolePane({required this.cubit});

  final NmapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BlocBuilder<NmapCubit, NmapState>(
          bloc: cubit,
          buildWhen: (previous, current) =>
              previous.phase != current.phase ||
              previous.outcome != current.outcome ||
              previous.exitCode != current.exitCode ||
              previous.elapsed != current.elapsed ||
              previous.reportLoading != current.reportLoading,
          builder: (context, state) => _StatusRow(cubit: cubit, state: state),
        ),
        BlocBuilder<NmapCubit, NmapState>(
          bloc: cubit,
          buildWhen: (previous, current) =>
              previous.reportError != current.reportError,
          builder: (context, state) {
            if (state.reportError == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: DdSpacing.sm),
              child: DdAlert(message: state.reportError!),
            );
          },
        ),
        BlocBuilder<NmapCubit, NmapState>(
          bloc: cubit,
          buildWhen: (previous, current) =>
              previous.phase != current.phase ||
              previous.report != current.report,
          builder: (context, state) {
            if (state.phase != NmapPhase.finished || state.report == null) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: DdSpacing.sm),
              child: _ResultTabs(
                cubit: cubit,
                hostCount: state.reportHosts.length,
              ),
            );
          },
        ),
        const SizedBox(height: DdSpacing.sm),
        Expanded(
          child: BlocBuilder<NmapCubit, NmapState>(
            bloc: cubit,
            buildWhen: (previous, current) =>
                previous.lines.length != current.lines.length ||
                previous.lines != current.lines ||
                previous.truncated != current.truncated,
            builder: (context, state) =>
                NmapConsoleView(lines: state.lines, truncated: state.truncated),
          ),
        ),
      ],
    );
  }
}

class _ResultTabs extends StatelessWidget {
  const _ResultTabs({required this.cubit, required this.hostCount});

  final NmapCubit cubit;
  final int hostCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DdButton(
            label: 'Resultados ($hostCount)',
            icon: Icons.dns_outlined,
            dense: true,
            onPressed: cubit.showResults,
          ),
        ),
        const SizedBox(width: DdSpacing.sm),
        Expanded(
          child: DdButton(
            label: 'Consola',
            icon: Icons.terminal,
            dense: true,
            selected: true,
            onPressed: null,
          ),
        ),
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.cubit, required this.state});

  final NmapCubit cubit;
  final NmapState state;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch ((state.phase, state.outcome)) {
      (NmapPhase.running, _) => (AppColors.info, 'Ejecutando…'),
      (_, NmapRunOutcome.completed) => (AppColors.success, 'Completado'),
      (_, NmapRunOutcome.cancelled) => (AppColors.warning, 'Detenido'),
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

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DdStatusIndicator(color: color, label: label),
              const SizedBox(height: 2),
              DdText(
                state.reportLoading ? 'Procesando descubrimientos…' : duration,
                variant: DdTextVariant.caption,
                color: state.reportLoading
                    ? AppColors.info
                    : AppColors.textSecondary,
              ),
            ],
          ),
        ),
        if (state.phase == NmapPhase.running)
          SizedBox(
            width: 110,
            child: DdButton(
              label: 'Detener',
              icon: Icons.stop,
              dense: true,
              danger: true,
              onPressed: cubit.stop,
            ),
          )
        else ...[
          SizedBox(
            width: 92,
            child: DdButton(
              label: 'Editar',
              icon: Icons.edit_outlined,
              dense: true,
              onPressed: cubit.edit,
            ),
          ),
          const SizedBox(width: DdSpacing.sm),
          SizedBox(
            width: 92,
            child: DdButton(
              label: 'Nuevo',
              icon: Icons.add,
              dense: true,
              onPressed: cubit.newScan,
            ),
          ),
        ],
      ],
    );
  }
}
