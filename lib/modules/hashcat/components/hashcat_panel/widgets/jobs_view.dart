import 'dart:async';

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';

/// Saved jobs view.
///
/// The list is rendered inside the panel-level `DdScrollArea`; this widget only
/// owns the transient two-tap confirmation and the retry target of the last
/// failed job action. All loading, refreshing and polling goes through
/// [HashcatCubit], so leaving the view leaves no timers behind.
final class JobsView extends StatefulWidget {
  const JobsView({
    super.key,
    required this.state,
    required this.cubit,
    this.onShare,
  });

  final HashcatState state;
  final HashcatCubit cubit;

  /// Opens the given saved job in the sharing feature; hidden when null.
  final ValueChanged<String>? onShare;

  @override
  State<JobsView> createState() => _JobsViewState();
}

enum _JobAction { resume, delete }

class _JobsViewState extends State<JobsView> {
  String? _confirmDeleteJobId;
  ({_JobAction kind, String jobId})? _pendingRetry;

  @override
  void initState() {
    super.initState();
    // Opening the view refreshes once. If the cubit is already loading the
    // history, the in-flight request is reused instead of duplicating it.
    if (!widget.state.jobsLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(widget.cubit.refreshJobs());
      });
    }
  }

  @override
  void didUpdateWidget(JobsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A deleted or filtered-out job must not keep a pending confirmation.
    final jobId = _confirmDeleteJobId;
    if (jobId != null && !widget.state.jobs.any((job) => job.id == jobId)) {
      _confirmDeleteJobId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final jobs = state.jobs;
    final loading = state.jobsLoading;
    final error = state.error;

    return DdPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: DdText(
                  'Jobs guardados',
                  variant: DdTextVariant.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Semantics(
                button: true,
                label: 'Actualizar trabajos',
                child: DdIconButton(
                  key: const ValueKey<String>('jobs-refresh'),
                  icon: Icons.refresh,
                  size: 40,
                  onPressed: loading ? null : () => unawaited(_refresh()),
                ),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: DdSpacing.sm),
            DdAlert(
              key: const ValueKey<String>('jobs-error'),
              message: error.message,
              onRetry: _retry,
            ),
          ],
          const SizedBox(height: DdSpacing.sm),
          if (loading && jobs.isEmpty)
            const DdProgress(
              key: ValueKey<String>('jobs-loading'),
              label: 'Cargando trabajos…',
            )
          else if (jobs.isEmpty && error == null)
            const DdText(
              'No hay trabajos guardados. '
              'El progreso se guarda al iniciar un trabajo.',
              key: ValueKey<String>('jobs-empty'),
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
            )
          else
            for (var index = 0; index < jobs.length; index++) ...[
              if (index > 0) const SizedBox(height: DdSpacing.sm),
              _JobCard(
                job: jobs[index],
                confirmingDelete: _confirmDeleteJobId == jobs[index].id,
                onResume: _resume,
                onDelete: _onDeletePressed,
                onSelect: _select,
                onShare: widget.onShare,
              ),
            ],
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _pendingRetry = null);
    await widget.cubit.refreshJobs();
  }

  Future<void> _resume(String jobId) async {
    await widget.cubit.resumeJob(jobId);
    if (!mounted) return;
    final failed =
        widget.cubit.state.error != null &&
        widget.cubit.state.phase != HashcatPhase.running;
    setState(() {
      _confirmDeleteJobId = null;
      _pendingRetry = failed ? (kind: _JobAction.resume, jobId: jobId) : null;
    });
  }

  Future<void> _delete(String jobId) async {
    await widget.cubit.deleteJob(jobId);
    if (!mounted) return;
    final stillPresent = widget.cubit.state.jobs.any((job) => job.id == jobId);
    final failed = stillPresent && widget.cubit.state.error != null;
    setState(() {
      _confirmDeleteJobId = null;
      _pendingRetry = failed ? (kind: _JobAction.delete, jobId: jobId) : null;
    });
  }

  void _select(String jobId) {
    setState(() => _confirmDeleteJobId = null);
    widget.cubit.selectJob(jobId);
  }

  void _onDeletePressed(String jobId) {
    if (_confirmDeleteJobId == jobId) {
      setState(() => _confirmDeleteJobId = null);
      unawaited(_delete(jobId));
      return;
    }
    setState(() => _confirmDeleteJobId = jobId);
  }

  void _retry() {
    final pending = _pendingRetry;
    if (pending == null) {
      unawaited(_refresh());
      return;
    }
    switch (pending.kind) {
      case _JobAction.resume:
        unawaited(_resume(pending.jobId));
      case _JobAction.delete:
        unawaited(_delete(pending.jobId));
    }
  }
}

/// One saved job with its persisted summary and touch actions.
final class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.confirmingDelete,
    required this.onResume,
    required this.onDelete,
    required this.onSelect,
    this.onShare,
  });

  final HashcatJob job;
  final bool confirmingDelete;
  final void Function(String jobId) onResume;
  final void Function(String jobId) onDelete;
  final void Function(String jobId) onSelect;
  final void Function(String jobId)? onShare;

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    // `isActive` also covers the manual pause, which keeps the restore file
    // usable and must stay resumable/deletable. Only a live hashcat process
    // blocks deletion: running or thermally paused.
    final highlighted = job.status.isActive;
    final live =
        job.status == HashcatJobStatus.running ||
        job.status == HashcatJobStatus.pausedThermal;
    final fileName = _fileName(job.hashPath);
    final canResume = job.isResumable;
    final canDelete = !live;
    final canSelect =
        job.status == HashcatJobStatus.completed ||
        job.status == HashcatJobStatus.exhausted ||
        job.status == HashcatJobStatus.failed;

    final actions = <Widget>[
      if (canResume)
        Semantics(
          button: true,
          label: 'Reanudar',
          child: DdIconButton(
            key: ValueKey<String>('job-resume-${job.id}'),
            icon: Icons.play_arrow,
            size: 40,
            selected: true,
            onPressed: () => onResume(job.id),
          ),
        ),
      if (canSelect)
        Semantics(
          button: true,
          label: 'Ver resultados',
          child: DdIconButton(
            key: ValueKey<String>('job-results-${job.id}'),
            icon: Icons.visibility,
            size: 40,
            onPressed: () => onSelect(job.id),
          ),
        ),
      if (onShare != null)
        Semantics(
          button: true,
          label: 'Compartir',
          child: DdIconButton(
            key: ValueKey<String>('job-share-${job.id}'),
            icon: Icons.ios_share,
            size: 40,
            onPressed: () => onShare!(job.id),
          ),
        ),
      if (canDelete)
        Semantics(
          button: true,
          label: confirmingDelete ? 'Confirmar eliminación' : 'Eliminar',
          child: DdIconButton(
            key: ValueKey<String>('job-delete-${job.id}'),
            icon: confirmingDelete ? Icons.check : Icons.delete_outline,
            size: 40,
            danger: true,
            onPressed: () => onDelete(job.id),
          ),
        ),
    ];

    return Container(
      key: ValueKey<String>('job-card-${job.id}'),
      padding: EdgeInsets.all(compact ? DdSpacing.sm : DdSpacing.md),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.surfaceAlt : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlighted ? AppColors.primary : AppColors.border,
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DdText(
                  job.targetLabel.trim().isEmpty
                      ? 'Sin objetivo'
                      : job.targetLabel,
                  variant: DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              DdStatusIndicator(
                key: ValueKey<String>('job-status-${job.id}'),
                color: _statusColor(job.status),
                label: job.status.label,
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.xs),
          DdInfoRow(
            key: ValueKey<String>('job-progress-${job.id}'),
            label: 'Progreso',
            value: _progressLabel(job),
            mono: true,
          ),
          if (job.progressTotal > 0) ...[
            const SizedBox(height: DdSpacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                key: ValueKey<String>('job-progress-bar-${job.id}'),
                value: job.progressFraction,
                minHeight: 3,
                color: highlighted
                    ? _statusColor(job.status)
                    : AppColors.primary,
                backgroundColor: AppColors.surfaceAlt,
              ),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: DdSpacing.xs),
            Wrap(
              spacing: DdSpacing.sm,
              runSpacing: DdSpacing.xs,
              children: actions,
            ),
          ],
          const SizedBox(height: DdSpacing.xs),
          DdExpansionPanel(
            key: ValueKey<String>('job-details-${job.id}'),
            title: 'Detalles',
            subtitle: 'Perfil · Dispositivo · Fecha',
            icon: Icons.info_outline,
            initiallyExpanded: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DdInfoRow(
                  label: 'Perfil',
                  value: HashcatEffortProfile.fromId(job.profileId).label,
                ),
                DdInfoRow(label: 'Dispositivo', value: _deviceLabel(job)),
                DdInfoRow(
                  label: 'Actualizado',
                  value: Format.dateTime(job.updatedAt),
                ),
                if (job.maxTemperatureC != null)
                  DdInfoRow(
                    key: ValueKey<String>('job-temperature-${job.id}'),
                    label: 'Temp. máx.',
                    value: Format.temperature(job.maxTemperatureC),
                  ),
                if (job.findings.isNotEmpty)
                  DdInfoRow(
                    label: 'Hallazgos',
                    value: '${job.findings.length}',
                  ),
                if (fileName != null)
                  DdInfoRow(label: 'Archivo', value: fileName, mono: true),
              ],
            ),
          ),
          if (live) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Trabajo activo: no se puede eliminar.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ],
          if (confirmingDelete) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Tocá otra vez para confirmar.',
              key: ValueKey<String>('jobs-confirm-hint'),
              variant: DdTextVariant.caption,
              color: AppColors.warning,
            ),
          ],
        ],
      ),
    );
  }

  static String _deviceLabel(HashcatJob job) {
    final name = job.deviceName.trim();
    return name.isEmpty
        ? job.deviceType.label
        : '$name · ${job.deviceType.label}';
  }

  static String _progressLabel(HashcatJob job) {
    final total = job.progressTotal;
    if (total <= 0) {
      return job.progressDone > 0
          ? '${job.progressDone} procesados'
          : 'Sin progreso guardado';
    }
    final percent = (job.progressFraction * 100).round();
    return '${job.progressDone} / $total ($percent%)';
  }

  /// Only the file name is shown: absolute target paths stay off the LCD.
  static String? _fileName(String path) {
    final normalized = path.replaceAll('\\', '/').trim();
    if (normalized.isEmpty) return null;
    final index = normalized.lastIndexOf('/');
    final name = index < 0 ? normalized : normalized.substring(index + 1);
    return name.isEmpty ? null : name;
  }

  static Color _statusColor(HashcatJobStatus status) {
    return switch (status) {
      HashcatJobStatus.running => AppColors.primary,
      HashcatJobStatus.paused ||
      HashcatJobStatus.pausedThermal => AppColors.warning,
      HashcatJobStatus.completed => AppColors.success,
      HashcatJobStatus.exhausted => AppColors.info,
      HashcatJobStatus.failed => AppColors.danger,
      HashcatJobStatus.queued ||
      HashcatJobStatus.stopped => AppColors.textSecondary,
    };
  }
}
