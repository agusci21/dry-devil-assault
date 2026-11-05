import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_result_screen.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';

/// Saved handshake captures. Selecting one opens the shared result screen.
final class HandshakeHistoryPanel extends StatefulWidget {
  const HandshakeHistoryPanel({
    super.key,
    this.cubit,
    this.ownsCubit = true,
    this.onDetailChanged,
  });

  final HandshakeHistoryCubit? cubit;
  final bool ownsCubit;

  /// Tells the shell whether a saved capture detail is open, so the shell
  /// header can hide and leave a single top bar.
  final ValueChanged<bool>? onDetailChanged;

  @override
  State<HandshakeHistoryPanel> createState() => _HandshakeHistoryPanelState();
}

class _HandshakeHistoryPanelState extends State<HandshakeHistoryPanel> {
  late final HandshakeHistoryCubit _cubit =
      widget.cubit ?? IoCManager.get<HandshakeHistoryCubit>();
  HandshakeRecord? _selected;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.load();
    });
  }

  @override
  void dispose() {
    if (widget.ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HandshakeHistoryCubit, HandshakeHistoryState>(
      bloc: _cubit,
      builder: (BuildContext context, HandshakeHistoryState state) {
        final selected = _selected;
        if (selected != null) return _buildDetail(selected);
        return switch (state) {
          HandshakeHistoryInitial() || HandshakeHistoryLoading() =>
            const DdProgress(label: 'Cargando capturas…'),
          HandshakeHistoryFailed() => DdAlert(
            message: 'No se pudieron cargar las capturas.',
            onRetry: _cubit.load,
          ),
          HandshakeHistoryLoaded(:final records) => _buildList(records),
        };
      },
    );
  }

  Widget _buildDetail(HandshakeRecord record) {
    final conversion = record.hasHashes
        ? HandshakeConversion(
            hashCount: record.hashCount,
            eapolCount: record.eapolCount,
            pmkidCount: record.pmkidCount,
            essidCount: {for (final network in record.networks) network.ssid}
                .length,
            networks: record.networks,
          )
        : null;
    return HandshakeResultScreen(
      title: record.targetLabel,
      subtitle:
          '${Format.dateTime(record.finishedAt)} · '
          '${handshakeOutcomeLabel(record.outcome)} · '
          '${Format.uptime(record.duration.inSeconds)} · '
          '${record.interfaceName}',
      stats: HandshakeStats(
        accessPoints: record.accessPointCount,
        clients: record.clientCount,
        eapol: record.eapolCount,
        pmkid: record.pmkidCount,
      ),
      conversion: conversion,
      hashPath: record.hashPath,
      conversionError: record.error,
      capturePath: record.capturePath,
      saved: true,
      onBack: () {
        setState(() => _selected = null);
        widget.onDetailChanged?.call(false);
      },
    );
  }

  Widget _buildList(List<HandshakeRecord> records) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DdText(
                '${records.length} '
                '${records.length == 1 ? 'captura' : 'capturas'}',
                variant: DdTextVariant.body,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: DdSpacing.sm),
            Semantics(
              button: true,
              label: 'Actualizar historial',
              child: DdIconButton(
                icon: Icons.refresh,
                size: 40,
                onPressed: _cubit.load,
              ),
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.sm),
        Expanded(
          child: records.isEmpty
              ? const Center(
                  child: DdText(
                    'Sin capturas guardadas.',
                    variant: DdTextVariant.body,
                    color: AppColors.textSecondary,
                    textAlign: TextAlign.center,
                  ),
                )
              : DdScrollArea(
                  buttonSize: 40,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var index = 0; index < records.length; index++) ...[
                        _CaptureTile(
                          record: records[index],
                          onTap: () {
                            setState(() => _selected = records[index]);
                            widget.onDetailChanged?.call(true);
                          },
                        ),
                        if (index < records.length - 1)
                          const SizedBox(height: DdSpacing.sm),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _CaptureTile extends StatelessWidget {
  const _CaptureTile({required this.record, required this.onTap});

  final HandshakeRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Abrir captura de ${record.targetLabel}',
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.all(DdSpacing.sm + DdSpacing.xs),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DdText(
                        record.targetLabel,
                        variant: DdTextVariant.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: DdSpacing.sm),
                    DdText(
                      Format.dateTime(record.finishedAt),
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                DdText(
                  '${record.hashCount} hashes · '
                  '${record.eapolCount} EAPOL · ${record.pmkidCount} PMKID · '
                  '${record.passive ? 'pasivo' : 'activo'}',
                  variant: DdTextVariant.caption,
                  color: record.hasHashes
                      ? AppColors.success
                      : AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                DdText(
                  '${record.interfaceName} · '
                  '${Format.uptime(record.duration.inSeconds)} · '
                  '${_outcomeLabel(record.outcome)}',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _outcomeLabel(HandshakeOutcome outcome) =>
      handshakeOutcomeLabel(outcome);
}
