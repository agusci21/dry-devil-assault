import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_metric_dial.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/hashcat_console.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/temperature_indicator.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';

/// Live execution view: status, progress, findings, controls and console.
final class RunView extends StatefulWidget {
  const RunView({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  @override
  State<RunView> createState() => _RunViewState();
}

class _RunViewState extends State<RunView> {
  static const double _actionWidth = 152;

  bool _showPasswords = false;
  bool _stopArmed = false;

  HashcatState get _state => widget.state;
  HashcatCubit get _cubit => widget.cubit;

  @override
  void didUpdateWidget(RunView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A phase change (pause/resume/finish) disarms the pending stop.
    if (oldWidget.state.phase != widget.state.phase) _stopArmed = false;
    // A different job starts with the passwords masked again.
    if (oldWidget.state.job?.id != widget.state.job?.id) {
      _showPasswords = false;
      _stopArmed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final job = state.job;
    final status = _statusOf(state);
    final threshold = job?.tempThresholdC ?? state.tempThresholdC;
    final autoPause =
        state.autoPauseEnabled || (job?.autoPauseEnabled ?? false);
    final pausedThermal =
        state.pausedByThermal || job?.status == HashcatJobStatus.pausedThermal;
    final finishedByTemperature =
        state.isTerminal &&
        (state.thermalLevel == HashcatThermalLevel.critical ||
            state.pausedByThermal);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: DdSpacing.sm,
          runSpacing: DdSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DdStatusIndicator(
              key: const ValueKey<String>('run-status'),
              color: status.color,
              label: status.label,
            ),
            if (job != null)
              DdText(
                '${HashcatEffortProfile.fromId(job.profileId).label}'
                ' · ${_deviceLabel(state)}',
                key: const ValueKey<String>('run-summary'),
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
          ],
        ),
        if (state.error != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(message: state.error!.message),
        ],
        if (finishedByTemperature) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(
            key: const ValueKey<String>('run-thermal-banner'),
            message:
                'El trabajo se detuvo por temperatura '
                '(umbral $threshold °C).',
          ),
        ],
        const SizedBox(height: DdSpacing.sm),
        _ProgressSection(state: state),
        if (state.findings.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.md),
          _findings(state.findings),
        ],
        const SizedBox(height: DdSpacing.md),
        _actions(state),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          key: const ValueKey<String>('run-details'),
          title: 'Detalles',
          subtitle: 'Perfil · Dispositivo · Temperatura',
          icon: Icons.tune,
          child: _details(
            job: job,
            state: state,
            threshold: threshold,
            autoPause: autoPause,
            pausedThermal: pausedThermal,
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          key: const ValueKey<String>('run-console'),
          title: 'Consola',
          subtitle: '${state.consoleLines.length} líneas',
          icon: Icons.terminal,
          child: HashcatConsole(
            lines: state.consoleLines,
            truncated: state.consoleTruncated,
          ),
        ),
      ],
    );
  }

  Widget _details({
    required HashcatJob? job,
    required HashcatState state,
    required int threshold,
    required bool autoPause,
    required bool pausedThermal,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DdInfoRow(
          label: 'Perfil',
          value: HashcatEffortProfile.fromId(job?.profileId).label,
        ),
        DdInfoRow(label: 'Dispositivo', value: _deviceLabel(state)),
        DdInfoRow(
          label: 'Restore',
          value: _restoreAvailable(job) ? 'Disponible' : 'No disponible',
        ),
        const SizedBox(height: DdSpacing.xs),
        const DdText(
          'El progreso se guarda automáticamente.',
          key: ValueKey<String>('run-saved-note'),
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.sm),
        TemperatureIndicator(
          currentC: state.temperatureC?.round(),
          thresholdC: threshold,
          autoPauseEnabled: autoPause,
          pausedThermal: pausedThermal,
        ),
      ],
    );
  }

  Widget _findings(List<HashcatFinding> findings) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(
          'Hallazgos (${findings.length})',
          variant: DdTextVariant.heading,
        ),
        const SizedBox(height: DdSpacing.xs),
        DdButton(
          key: const ValueKey<String>('run-toggle-passwords'),
          label: _showPasswords ? 'Ocultar contraseñas' : 'Ver contraseñas',
          icon: _showPasswords ? Icons.visibility_off : Icons.visibility,
          onPressed: () => setState(() => _showPasswords = !_showPasswords),
        ),
        for (final finding in findings) ...[
          DdInfoRow(label: 'Hash', value: _shortHash(finding.hash), mono: true),
          DdInfoRow(
            label: 'Contraseña',
            value: _showPasswords ? finding.password : finding.maskedPassword,
            mono: true,
          ),
        ],
      ],
    );
  }

  Widget _actions(HashcatState state) {
    final paused = state.phase == HashcatPhase.paused;
    final running = state.phase == HashcatPhase.running;
    final terminal = state.isTerminal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: DdSpacing.sm,
          runSpacing: DdSpacing.sm,
          children: [
            if (running)
              _actionButton(
                key: 'run-pause',
                label: 'Pausar',
                icon: Icons.pause,
                onPressed: _cubit.pause,
              ),
            if (paused)
              _actionButton(
                key: 'run-resume',
                label: 'Reanudar',
                icon: Icons.play_arrow,
                selected: true,
                onPressed: _cubit.resume,
              ),
            if (running || paused)
              _actionButton(
                key: 'run-stop',
                label: _stopArmed ? 'Confirmar detener' : 'Detener',
                icon: Icons.stop,
                danger: true,
                onPressed: _stopArmed
                    ? () {
                        setState(() => _stopArmed = false);
                        _cubit.stop();
                      }
                    : () => setState(() => _stopArmed = true),
              ),
            if (state.phase == HashcatPhase.failed)
              _actionButton(
                key: 'run-retry',
                label: 'Reintentar',
                icon: Icons.refresh,
                onPressed: _cubit.retry,
              ),
            if (terminal) ...[
              _actionButton(
                key: 'run-back',
                label: 'Volver',
                icon: Icons.arrow_back,
                onPressed: _cubit.load,
              ),
              _actionButton(
                key: 'run-new',
                label: 'Nuevo trabajo',
                icon: Icons.add,
                onPressed: _cubit.load,
              ),
            ],
          ],
        ),
        if (_stopArmed)
          const Padding(
            padding: EdgeInsets.only(top: DdSpacing.xs),
            child: DdText(
              'Tocá otra vez para confirmar.',
              key: ValueKey<String>('run-stop-hint'),
              variant: DdTextVariant.caption,
              color: AppColors.warning,
            ),
          ),
      ],
    );
  }

  Widget _actionButton({
    required String key,
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    bool selected = false,
    bool danger = false,
  }) {
    return SizedBox(
      width: _actionWidth,
      child: DdButton(
        key: ValueKey<String>(key),
        label: label,
        icon: icon,
        dense: true,
        selected: selected,
        danger: danger,
        onPressed: onPressed,
      ),
    );
  }

  static _RunStatus _statusOf(HashcatState state) {
    if (state.pausedByThermal ||
        state.job?.status == HashcatJobStatus.pausedThermal) {
      return const _RunStatus('Pausado por temperatura', AppColors.warning);
    }
    return switch (state.phase) {
      HashcatPhase.idle => const _RunStatus(
        'En espera',
        AppColors.textSecondary,
      ),
      HashcatPhase.loading => const _RunStatus('Cargando', AppColors.info),
      HashcatPhase.starting => const _RunStatus('Iniciando…', AppColors.info),
      HashcatPhase.running => const _RunStatus('Ejecutando', AppColors.primary),
      HashcatPhase.paused => const _RunStatus('Pausado', AppColors.warning),
      HashcatPhase.failed => const _RunStatus('Falló', AppColors.danger),
      HashcatPhase.finished => _finishedStatus(state.job?.status),
    };
  }

  static _RunStatus _finishedStatus(HashcatJobStatus? status) {
    return switch (status) {
      HashcatJobStatus.exhausted => const _RunStatus('Agotado', AppColors.info),
      HashcatJobStatus.stopped => const _RunStatus(
        'Detenido',
        AppColors.textSecondary,
      ),
      HashcatJobStatus.failed => const _RunStatus('Falló', AppColors.danger),
      _ => const _RunStatus('Completado', AppColors.success),
    };
  }

  static String _deviceLabel(HashcatState state) {
    final job = state.job;
    if (job != null && job.deviceName.trim().isNotEmpty) {
      return '${job.deviceName} · ${job.deviceType.label}';
    }
    final device = state.selectedDevice;
    return device == null
        ? 'Sin dispositivo'
        : '${device.name} · ${device.type.label}';
  }

  static bool _restoreAvailable(HashcatJob? job) {
    final path = job?.restoreFilePath.trim() ?? '';
    return path.isNotEmpty;
  }

  static String _shortHash(String hash) {
    if (hash.length <= 36) return hash;
    return '${hash.substring(0, 32)}…';
  }
}

/// One row of the progress block, only rendered when there is live data.
final class _ProgressSection extends StatelessWidget {
  const _ProgressSection({required this.state});

  final HashcatState state;

  @override
  Widget build(BuildContext context) {
    final total = state.progressTotal > 0
        ? state.progressTotal
        : state.job?.progressTotal ?? 0;
    final done = state.progressTotal > 0
        ? state.progressDone
        : state.job?.progressDone ?? 0;
    final waiting =
        !state.isTerminal &&
        total <= 0 &&
        state.speedHps == null &&
        state.etaSeconds == null;

    if (waiting) {
      return const DdText(
        'Esperando datos…',
        key: ValueKey<String>('run-waiting'),
        variant: DdTextVariant.body,
        color: AppColors.textSecondary,
      );
    }

    final fraction = total > 0
        ? (done / total).clamp(0.0, 1.0)
        : state.progressFraction;
    final percent = (fraction * 100).round();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        DdMetricDial(
          key: const ValueKey<String>('run-percent'),
          value: percent,
          label: 'Progreso %',
          color: fraction >= 1 ? AppColors.success : AppColors.primary,
        ),
        const SizedBox(width: DdSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdInfoRow(
                key: const ValueKey<String>('run-progress'),
                label: 'Avance',
                value: '${_formatCount(done)} / ${_formatCount(total)}',
                mono: true,
              ),
              DdInfoRow(
                key: const ValueKey<String>('run-speed'),
                label: 'Velocidad',
                value: _formatSpeed(state.speedHps),
                mono: true,
              ),
              DdInfoRow(
                key: const ValueKey<String>('run-eta'),
                label: 'ETA',
                value: _formatEta(state.etaSeconds),
                mono: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class _RunStatus {
  const _RunStatus(this.label, this.color);

  final String label;
  final Color color;
}

/// Groups thousands with a dot, matching the Spanish kiosk locale.
String _formatCount(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) buffer.write('.');
    buffer.write(digits[index]);
  }
  return value < 0 ? '-$buffer' : buffer.toString();
}

String _formatSpeed(double? hps) {
  if (hps == null || hps < 0) return '—';
  if (hps >= 1e9) return '${(hps / 1e9).toStringAsFixed(1)} GH/s';
  if (hps >= 1e6) return '${(hps / 1e6).toStringAsFixed(1)} MH/s';
  if (hps >= 1e3) return '${(hps / 1e3).toStringAsFixed(1)} kH/s';
  return '${hps.toStringAsFixed(0)} H/s';
}

String _formatEta(int? seconds) {
  if (seconds == null || seconds < 0) return '—';
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final remaining = seconds % 60;
  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${remaining.toString().padLeft(2, '0')}';
}
