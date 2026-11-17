import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_event_view.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_result_screen.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';

/// Live capture screen and final summary.
///
/// The status and elapsed time live in the shell's single app bar; this view
/// never paints a second header. Stop/new/edit are grouped in the app bar and
/// its speed dials.
final class HandshakeExecutionView extends StatelessWidget {
  const HandshakeExecutionView({super.key, required this.cubit});

  final HandshakeCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HandshakeCubit, HandshakeState>(
      bloc: cubit,
      buildWhen: (previous, current) =>
          previous.phase != current.phase ||
          previous.outcome != current.outcome ||
          previous.autoStopped != current.autoStopped ||
          previous.view != current.view ||
          previous.events.length != current.events.length ||
          previous.events != current.events ||
          previous.eventsTruncated != current.eventsTruncated ||
          previous.stats != current.stats ||
          previous.elapsed != current.elapsed ||
          previous.conversion != current.conversion ||
          previous.conversionError != current.conversionError ||
          previous.hashPath != current.hashPath ||
          previous.capturePath != current.capturePath ||
          previous.finishing != current.finishing ||
          previous.historySaved != current.historySaved ||
          previous.historyError != current.historyError ||
          previous.injectionStatus != current.injectionStatus,
      builder: (context, state) {
        if (state.phase == HandshakePhase.finished &&
            state.view == HandshakeResultView.summary) {
          return HandshakeResultScreen(
            title: _targetLabel(state),
            subtitle: _resultSubtitle(state),
            stats: state.stats,
            conversion: state.conversion,
            hashPath: state.hashPath,
            conversionError: state.conversionError,
            capturePath: state.rawCapturePath,
            saved: state.historySaved,
            warning: state.historyError,
            onNew: cubit.newCapture,
            onEdit: cubit.edit,
          );
        }
        return _LivePane(state: state);
      },
    );
  }

  String _resultSubtitle(HandshakeState state) {
    final duration = state.elapsed == null
        ? '—'
        : Format.uptime(state.elapsed!.inSeconds);
    final outcome = state.autoStopped
        ? 'Handshake detectado'
        : handshakeOutcomeLabel(state.outcome);
    return '$outcome · $duration · ${_targetLabel(state)}'.trim();
  }

  String _targetLabel(HandshakeState state) {
    final targets = state.config.targets;
    return switch (targets.length) {
      0 => 'Todas las redes',
      1 => targets.first.displayName,
      _ => '${targets.length} redes',
    };
  }
}

class _LivePane extends StatelessWidget {
  const _LivePane({required this.state});

  final HandshakeState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.injectionStatus?.isWarning ?? false) ...[
          DdAlert(message: state.injectionStatus!.message),
          const SizedBox(height: DdSpacing.sm),
        ],
        if (state.capturePath != null) ...[
          DdText(
            'Guardando en ${state.capturePath}',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
        ],
        if (state.conversionError != null) ...[
          DdAlert(message: state.conversionError!),
          const SizedBox(height: DdSpacing.sm),
        ],
        if (state.historyError != null) ...[
          DdAlert(message: state.historyError!),
          const SizedBox(height: DdSpacing.sm),
        ],
        Expanded(
          child: HandshakeEventView(
            events: state.events,
            truncated: state.eventsTruncated,
            emptyLabel: state.finishing
                ? 'Procesando el pcapng y generando hashes…'
                : 'Esperando handshakes o PMKID…',
          ),
        ),
      ],
    );
  }
}
