import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_error_message.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_risk.dart';

/// Step 5: explicit start confirmation before launching the attack.
///
/// Shows the resolved configuration and the risk note. Starting is done from
/// the shell app bar, so the body only reviews the plan and reports missing
/// data.
final class DosConfirmStep extends StatelessWidget {
  const DosConfirmStep({super.key, required this.state});

  final DosState state;

  int? _intParam(String name) {
    final raw = state.params[name];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  String _textParam(String name) => state.params[name]?.toString() ?? '';

  bool _boolParam(String name) {
    final raw = state.params[name];
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      return switch (raw.trim().toLowerCase()) {
        'true' || '1' || 'yes' => true,
        _ => false,
      };
    }
    return false;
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

    final missing = state.missingReason;

    final port = _intParam('port');
    final path = _textParam('path').trim();
    final hasTls = spec.param('tls') != null;
    final tls = hasTls && _boolParam('tls');
    final rateLabel = spec.param('rate')?.label ?? 'Tasa';
    final interval = _intParam('interval');
    final duration = _intParam('duration');
    final count = _intParam('count');
    final rate = _intParam('rate');
    final concurrency = _intParam('concurrency');
    final interfaceName = _textParam('interface').trim();
    final bssid = _textParam('bssid').trim();
    final client = _textParam('client').trim();
    final spoofSource = _textParam('spoofSource').trim();
    final flood = _boolParam('flood');
    final randSource = _boolParam('randSource');
    final portSweep = _boolParam('portSweep');
    final tcpFlag = _textParam('tcpFlag').trim().toLowerCase();
    final dataSize = _intParam('dataSize');
    final ttl = _intParam('ttl');
    final sourcePort = _intParam('sourcePort');
    final window = _intParam('window');
    final fragment = _boolParam('fragment');
    final tos = _intParam('tos');
    final sourceIp = _textParam('sourceIp').trim();
    final dataLength = _intParam('dataLength');

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdInfoRow(label: 'Técnica', value: spec.label),
              DdInfoRow(label: 'Familia', value: spec.family.label),
              if (spec.requiresTarget && spec.family != DosFamily.wireless)
                DdInfoRow(
                  label: 'Objetivo',
                  value: state.target.trim().isEmpty
                      ? '—'
                      : state.target.trim(),
                ),
              if (port != null)
                DdInfoRow(label: 'Puerto', value: '$port', mono: true),
              if (spec.param('path') != null && path.isNotEmpty)
                DdInfoRow(label: 'Ruta', value: path, mono: true),
              if (hasTls)
                DdInfoRow(label: 'Esquema', value: tls ? 'HTTPS' : 'HTTP'),
              if (duration != null)
                DdInfoRow(label: 'Duración', value: '${duration}s'),
              if (count != null) DdInfoRow(label: 'Cantidad', value: '$count'),
              if (rate != null) DdInfoRow(label: rateLabel, value: '$rate'),
              if (concurrency != null)
                DdInfoRow(label: 'Concurrencia', value: '$concurrency'),
              if (spec.param('interval') != null && interval != null)
                DdInfoRow(label: 'Intervalo', value: '${interval}s'),
              if (interfaceName.isNotEmpty)
                DdInfoRow(
                  label: spec.family == DosFamily.wireless
                      ? 'Interfaz WiFi'
                      : 'Interfaz',
                  value: interfaceName,
                ),
              if (bssid.isNotEmpty)
                DdInfoRow(label: 'BSSID', value: bssid, mono: true),
              if (client.isNotEmpty)
                DdInfoRow(label: 'Cliente', value: client, mono: true),
              if (spoofSource.isNotEmpty)
                DdInfoRow(
                  label: 'Fuente spoofeada',
                  value: spoofSource,
                  mono: true,
                ),
              if (flood)
                const DdInfoRow(
                  label: 'Sin pausa',
                  value: '--flood',
                  mono: true,
                ),
              if (randSource)
                const DdInfoRow(
                  label: 'Origen aleatorio',
                  value: '--rand-source',
                  mono: true,
                ),
              if (portSweep)
                const DdInfoRow(
                  label: 'Puerto rotativo',
                  value: '-p ++1',
                  mono: true,
                ),
              if (tcpFlag.isNotEmpty && tcpFlag != 'syn')
                DdInfoRow(
                  label: 'Bandera TCP',
                  value: tcpFlag.toUpperCase(),
                  mono: true,
                ),
              if (dataSize != null && dataSize > 0)
                DdInfoRow(label: 'Payload', value: '$dataSize B'),
              if (ttl != null && ttl > 0)
                DdInfoRow(label: 'TTL', value: '$ttl'),
              if (sourcePort != null && sourcePort > 0)
                DdInfoRow(label: 'Puerto origen', value: '$sourcePort'),
              if (window != null && window > 0)
                DdInfoRow(label: 'Ventana TCP', value: '$window'),
              if (fragment)
                const DdInfoRow(label: 'Fragmentado', value: '-f', mono: true),
              if (tos != null && tos > 0)
                DdInfoRow(label: 'TOS', value: '$tos'),
              if (sourceIp.isNotEmpty)
                DdInfoRow(label: 'IP de origen', value: sourceIp, mono: true),
              if (dataLength != null && dataLength > 0)
                DdInfoRow(label: 'Payload nping', value: '$dataLength B'),
              DdInfoRow(label: 'Riesgo', value: spec.risk.label, mono: false),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        if (spec.family == DosFamily.wireless) ...[
          const DdAlert(
            message:
                'Se activará modo monitor y se cortará la conexión WiFi durante '
                'la prueba',
          ),
          const SizedBox(height: DdSpacing.sm),
        ],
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

    return DdScrollArea(
      buttonSize: 40,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.error != null) ...[
            DdAlert(message: dosErrorMessage(state.error)),
            const SizedBox(height: DdSpacing.sm),
          ],
          if (missing != null) ...[
            DdText(
              missing,
              variant: DdTextVariant.caption,
              color: AppColors.warning,
            ),
            const SizedBox(height: DdSpacing.sm),
          ],
          DdExpansionPanel(
            title: 'Resumen de la prueba',
            subtitle: 'Técnica, objetivo y parámetros',
            icon: Icons.fact_check_outlined,
            initiallyExpanded: true,
            child: summary,
          ),
        ],
      ),
    );
  }
}
