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
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_result_screen.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

/// Saved scans list. Selecting one opens the same result screen used live.
final class NmapHistoryPanel extends StatefulWidget {
  const NmapHistoryPanel({
    super.key,
    this.cubit,
    this.ownsCubit = true,
    this.onRescanHost,
    this.onRunSuggestion,
    this.onAuditVulnerabilities,
    this.onDetailChanged,
  });

  final NmapHistoryCubit? cubit;
  final bool ownsCubit;
  final ValueChanged<NmapHost>? onRescanHost;
  final ValueChanged<NmapScanConfig>? onRunSuggestion;
  final ValueChanged<NmapHost>? onAuditVulnerabilities;

  /// Tells the shell whether a saved scan detail is open, so the shell header
  /// can hide and leave a single top bar.
  final ValueChanged<bool>? onDetailChanged;

  @override
  State<NmapHistoryPanel> createState() => _NmapHistoryPanelState();
}

class _NmapHistoryPanelState extends State<NmapHistoryPanel> {
  late final NmapHistoryCubit _cubit =
      widget.cubit ?? IoCManager.get<NmapHistoryCubit>();
  NmapScanRecord? _selected;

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
    return BlocBuilder<NmapHistoryCubit, NmapHistoryState>(
      bloc: _cubit,
      builder: (BuildContext context, NmapHistoryState state) {
        if (_selected != null) {
          return _buildDetail(_selected!);
        }
        return switch (state) {
          NmapHistoryInitial() || NmapHistoryLoading() => const DdProgress(
            label: 'Cargando historial…',
          ),
          NmapHistoryFailed() => DdAlert(
            message: 'No se pudo cargar el historial.',
            onRetry: _cubit.load,
          ),
          NmapHistoryLoaded(:final records) => _buildList(records),
        };
      },
    );
  }

  Widget _buildDetail(NmapScanRecord record) {
    return NmapResultScreen(
      report: record.report ?? const NmapScanReport(hosts: []),
      title: record.network,
      subtitle:
          '${Format.dateTime(record.finishedAt)} · '
          '${_outcomeLabel(record.outcome)} · '
          '${Format.uptime(record.duration.inSeconds)} · '
          '${record.command}',
      onBack: () {
        setState(() => _selected = null);
        widget.onDetailChanged?.call(false);
      },
      saved: true,
      onRescanHost: widget.onRescanHost,
      onRunSuggestion: widget.onRunSuggestion,
      onAuditVulnerabilities: widget.onAuditVulnerabilities,
    );
  }

  Widget _buildList(List<NmapScanRecord> records) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DdText(
                '${records.length} ${records.length == 1 ? 'escaneo' : 'escaneos'}',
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
                    'Sin escaneos guardados.',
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
                        _HistoryTile(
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

  String _outcomeLabel(NmapScanOutcome outcome) {
    return switch (outcome) {
      NmapScanOutcome.completed => 'Completado',
      NmapScanOutcome.failed => 'Falló',
      NmapScanOutcome.cancelled => 'Detenido',
      NmapScanOutcome.timedOut => 'Sin actividad',
    };
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.record, required this.onTap});

  final NmapScanRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Abrir escaneo de ${record.network}',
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
                        record.network,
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
                  '${record.hostCount} hosts · ${record.openPortCount} abiertos · '
                  '${_outcomeLabel(record.outcome)}',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                DdText(
                  record.command,
                  variant: DdTextVariant.mono,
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

  String _outcomeLabel(NmapScanOutcome outcome) {
    return switch (outcome) {
      NmapScanOutcome.completed => 'Completado',
      NmapScanOutcome.failed => 'Falló',
      NmapScanOutcome.cancelled => 'Detenido',
      NmapScanOutcome.timedOut => 'Sin actividad',
    };
  }
}
