import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_cubit.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_console_view.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_error_message.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';

/// Running and finished view: compact status header, STOP/Nueva prueba and the
/// live console filling the remaining height.
///
/// On the 480x320 LCD the finished console and the recent history share the
/// same Expanded slot and are swapped with a large touch button; stacking both
/// would overflow the screen when the history is shown.
final class DosExecutionView extends StatefulWidget {
  const DosExecutionView({super.key, required this.cubit});

  final DosCubit cubit;

  @override
  State<DosExecutionView> createState() => _DosExecutionViewState();
}

class _DosExecutionViewState extends State<DosExecutionView> {
  bool _showHistory = false;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<DosCubit, DosState>(
      bloc: widget.cubit,
      listenWhen: (previous, current) => previous.phase != current.phase,
      listener: (context, state) {
        if (state.phase == DosPhase.running && _showHistory) {
          setState(() => _showHistory = false);
        }
      },
      buildWhen: (previous, current) =>
          previous.phase != current.phase ||
          previous.technique != current.technique ||
          previous.target != current.target ||
          previous.elapsedSeconds != current.elapsedSeconds ||
          previous.outcome != current.outcome ||
          previous.exitCode != current.exitCode ||
          previous.isStopping != current.isStopping ||
          previous.pid != current.pid ||
          previous.sessionId != current.sessionId ||
          previous.logs.length != current.logs.length ||
          previous.history.length != current.history.length ||
          previous.error != current.error,
      builder: (context, state) {
        final isRunning = state.phase == DosPhase.running;
        final (statusColor, statusLabel) = _status(state);
        final historyCount = state.history.length > 5
            ? 5
            : state.history.length;
        final showHistory =
            !isRunning && _showHistory && state.history.isNotEmpty;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DdPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DdStatusIndicator(
                          color: statusColor,
                          label: statusLabel,
                        ),
                      ),
                      const SizedBox(width: DdSpacing.sm),
                      DdText(
                        _mmss(state.elapsedSeconds),
                        variant: DdTextVariant.mono,
                      ),
                    ],
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  DdText(
                    _techniqueTarget(state),
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  DdText(
                    'PID ${state.pid ?? '—'} · Sesión ${state.sessionId ?? '—'}',
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!isRunning) ...[
                    const SizedBox(height: DdSpacing.xs),
                    DdText(
                      _resultLine(state),
                      variant: DdTextVariant.caption,
                      color: statusColor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (isRunning && state.error != null) ...[
                    const SizedBox(height: DdSpacing.xs),
                    DdText(
                      dosErrorMessage(state.error),
                      variant: DdTextVariant.caption,
                      color: AppColors.danger,
                      maxLines: 2,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: DdSpacing.sm),
            if (isRunning)
              DdButton(
                label: state.isStopping ? 'Deteniendo…' : 'Detener (STOP)',
                icon: Icons.stop_circle_outlined,
                danger: true,
                onPressed: state.isStopping ? null : widget.cubit.stop,
              )
            else
              Row(
                children: [
                  Expanded(
                    child: DdButton(
                      label: 'Nueva prueba',
                      icon: Icons.refresh,
                      onPressed: widget.cubit.reset,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.sm),
                  Expanded(
                    child: DdButton(
                      label: 'Historial ($historyCount)',
                      icon: Icons.history,
                      selected: _showHistory,
                      onPressed: state.history.isEmpty
                          ? null
                          : () => setState(() => _showHistory = !_showHistory),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: DdSpacing.sm),
            Expanded(
              child: showHistory
                  ? _DosHistoryList(history: state.history.take(5).toList())
                  : DosConsoleView(lines: state.logs),
            ),
          ],
        );
      },
    );
  }

  (Color, String) _status(DosState state) {
    if (state.phase == DosPhase.running) {
      return (AppColors.success, 'En ejecución');
    }
    return switch (state.outcome) {
      DosOutcome.completed => (AppColors.success, 'Completado'),
      DosOutcome.failed => (AppColors.danger, 'Falló'),
      DosOutcome.cancelled => (AppColors.warning, 'Detenido'),
      DosOutcome.interrupted => (AppColors.warning, 'Interrumpido'),
      DosOutcome.none => (AppColors.textSecondary, 'Finalizado'),
    };
  }

  String _resultLine(DosState state) {
    final exit = state.exitCode == null
        ? 'sin código'
        : 'exit ${state.exitCode}';
    return 'Resultado: ${_outcomeLabel(state.outcome)} · $exit';
  }

  String _techniqueTarget(DosState state) {
    final technique = state.technique?.label ?? 'Sin técnica';
    final target = state.target.trim();
    return target.isEmpty ? technique : '$technique · $target';
  }

  String _outcomeLabel(DosOutcome outcome) => switch (outcome) {
    DosOutcome.none => 'Sin resultado',
    DosOutcome.completed => 'Completado',
    DosOutcome.failed => 'Falló',
    DosOutcome.cancelled => 'Cancelado',
    DosOutcome.interrupted => 'Interrumpido',
  };

  String _mmss(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final minutes = safe ~/ 60;
    final seconds = safe % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
}

class _DosHistoryList extends StatelessWidget {
  const _DosHistoryList({required this.history});

  final List<DosRunRecord> history;

  Color _outcomeColor(DosOutcome outcome) => switch (outcome) {
    DosOutcome.none => AppColors.textSecondary,
    DosOutcome.completed => AppColors.success,
    DosOutcome.failed => AppColors.danger,
    DosOutcome.cancelled || DosOutcome.interrupted => AppColors.warning,
  };

  String _outcomeLabel(DosOutcome outcome) => switch (outcome) {
    DosOutcome.none => 'Sin resultado',
    DosOutcome.completed => 'Completado',
    DosOutcome.failed => 'Falló',
    DosOutcome.cancelled => 'Cancelado',
    DosOutcome.interrupted => 'Interrumpido',
  };

  String _technique(String techniqueId) => techniqueId.replaceAll('_', ' ');

  @override
  Widget build(BuildContext context) {
    return DdScrollArea(
      buttonSize: 40,
      padding: const EdgeInsets.all(DdSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final record in history)
            Padding(
              padding: const EdgeInsets.only(bottom: DdSpacing.sm),
              child: DdPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DdText(
                            _technique(record.techniqueId),
                            variant: DdTextVariant.body,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: DdSpacing.sm),
                        DdText(
                          _outcomeLabel(record.outcome),
                          variant: DdTextVariant.caption,
                          color: _outcomeColor(record.outcome),
                        ),
                      ],
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    DdText(
                      '${record.target.trim().isEmpty ? '—' : record.target.trim()}'
                      ' · ${Format.dateTime(record.startedAt)}',
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
