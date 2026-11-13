import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_error_message.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_risk.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

/// Step 5: explicit confirmation before launching the attack.
///
/// Shows the resolved configuration and the risk note. High-risk techniques
/// require an extra acknowledgement, and the start button stays disabled until
/// the required target data is complete.
final class DosConfirmStep extends StatelessWidget {
  const DosConfirmStep({
    super.key,
    required this.state,
    required this.onStart,
    required this.onAcknowledgedChanged,
  });

  final DosState state;
  final VoidCallback? onStart;
  final ValueChanged<bool> onAcknowledgedChanged;

  int? _intParam(String name) {
    final raw = state.params[name];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  String _textParam(String name) => state.params[name]?.toString() ?? '';

  bool _needsIp(DosTechniqueSpec spec) =>
      spec.family == DosFamily.transport ||
      spec.family == DosFamily.application ||
      spec.family == DosFamily.amplification ||
      spec.id == 'arp_flood' ||
      spec.id == 'tcp_exhaustion';

  bool _validIp(String text) {
    final parts = text.trim().split('.');
    if (parts.length != 4) return false;
    var allZero = true;
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) return false;
      if (value != 0) allZero = false;
    }
    return !allZero;
  }

  bool _validMac(String text) {
    final parts = text.trim().split(':');
    if (parts.length != 6) return false;
    var allZero = true;
    for (final part in parts) {
      if (part.length != 2) return false;
      final value = int.tryParse(part, radix: 16);
      if (value == null) return false;
      if (value != 0) allZero = false;
    }
    return !allZero;
  }

  String? _missingReason(DosTechniqueSpec spec) {
    if (_needsIp(spec) && !_validIp(state.target)) {
      return 'Completa la IP del objetivo antes de iniciar.';
    }
    if (spec.param('spoofSource') != null &&
        !_validIp(_textParam('spoofSource'))) {
      return 'Completa la IP de la víctima (fuente spoofeada).';
    }
    if (spec.param('interface') != null &&
        _textParam('interface').trim().isEmpty) {
      return 'Selecciona la interfaz de red.';
    }
    final bssid = spec.param('bssid');
    if (bssid != null && bssid.required && !_validMac(_textParam('bssid'))) {
      return 'Completa el BSSID del punto de acceso.';
    }
    return null;
  }

  Color _riskColor(DosRisk risk) => switch (risk) {
    DosRisk.low => AppColors.success,
    DosRisk.medium => AppColors.warning,
    DosRisk.high => AppColors.danger,
  };

  @override
  Widget build(BuildContext context) {
    final spec = state.technique;
    if (spec == null) {
      return const DdAlert(message: 'No hay una técnica seleccionada.');
    }

    final missing = _missingReason(spec);
    final canStart =
        onStart != null &&
        missing == null &&
        !state.isStarting &&
        (!state.isHighRisk || state.highRiskAcknowledged);

    final port = _intParam('port');
    final duration = _intParam('duration');
    final rate = _intParam('rate');
    final concurrency = _intParam('concurrency');
    final interfaceName = _textParam('interface').trim();
    final bssid = _textParam('bssid').trim();
    final spoofSource = _textParam('spoofSource').trim();

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdPanel(
          title: 'Resumen',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdInfoRow(label: 'Técnica', value: spec.label),
              DdInfoRow(label: 'Familia', value: spec.family.label),
              DdInfoRow(
                label: 'Objetivo',
                value: state.target.trim().isEmpty ? '—' : state.target.trim(),
              ),
              if (port != null)
                DdInfoRow(label: 'Puerto', value: '$port', mono: true),
              if (duration != null)
                DdInfoRow(label: 'Duración', value: '${duration}s'),
              if (rate != null) DdInfoRow(label: 'Tasa', value: '$rate'),
              if (concurrency != null)
                DdInfoRow(label: 'Concurrencia', value: '$concurrency'),
              if (interfaceName.isNotEmpty)
                DdInfoRow(label: 'Interfaz', value: interfaceName),
              if (bssid.isNotEmpty)
                DdInfoRow(label: 'BSSID', value: bssid, mono: true),
              if (spoofSource.isNotEmpty)
                DdInfoRow(
                  label: 'Fuente spoofeada',
                  value: spoofSource,
                  mono: true,
                ),
              DdInfoRow(label: 'Riesgo', value: spec.risk.label, mono: false),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdPanel(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: _riskColor(spec.risk),
                size: 24,
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdText(spec.riskNote, variant: DdTextVariant.body),
              ),
            ],
          ),
        ),
      ],
    );

    final startButton = DdButton(
      label: state.isStarting ? 'Iniciando…' : 'Iniciar prueba',
      icon: Icons.play_arrow,
      danger: true,
      onPressed: canStart ? onStart : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DdText('Confirmar prueba', variant: DdTextVariant.heading),
        const SizedBox(height: DdSpacing.xs),
        const DdText(
          'Revisa el objetivo y las condiciones. La ejecución comienza solo '
          'al pulsar «Iniciar prueba».',
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        if (state.isHighRisk) ...[
          const SizedBox(height: DdSpacing.sm),
          DdPanel(
            child: DdSwitch(
              label: spec.requires(DosRequirement.spoofing)
                  ? 'Entiendo el riesgo de spoofing'
                  : 'Entiendo el riesgo de la prueba',
              subtitle: spec.requires(DosRequirement.spoofing)
                  ? 'Confirmo que el resolver y la víctima están autorizados.'
                  : 'Confirmo que el objetivo está autorizado y asumo el '
                        'impacto.',
              value: state.highRiskAcknowledged,
              onChanged: onAcknowledgedChanged,
            ),
          ),
        ],
        if (state.error != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(message: dosErrorMessage(state.error)),
        ],
        if (missing != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdText(
            missing,
            variant: DdTextVariant.caption,
            color: AppColors.warning,
          ),
        ],
        const SizedBox(height: DdSpacing.sm),
        startButton,
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Resumen de la prueba',
          subtitle: 'Técnica, objetivo y parámetros',
          icon: Icons.fact_check_outlined,
          initiallyExpanded: false,
          child: summary,
        ),
      ],
    );
  }
}
