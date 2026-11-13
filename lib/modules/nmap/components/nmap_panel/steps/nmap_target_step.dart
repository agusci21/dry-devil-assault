import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_ip_target.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Hold cadence for the IP octets: one third of the generic 80 ms repeat.
const Duration _ipRepeatInterval = Duration(milliseconds: 240);

/// Step 1: IPv4/CIDR target selector with spinners and direct octet editing.
final class NmapTargetStep extends StatelessWidget {
  const NmapTargetStep({
    super.key,
    required this.config,
    required this.onChanged,
  });

  final NmapScanConfig config;
  final ValueChanged<NmapScanConfig> onChanged;

  static final List<int?> _maskOptions = [
    null,
    for (var mask = 0; mask <= 32; mask++) mask,
  ];

  NmapIpTarget get _ip =>
      NmapIpTarget.tryParse(config.targets) ?? NmapIpTarget.defaultTarget;

  void _applyIp(NmapIpTarget target) {
    onChanged(config.copyWith(targets: target.formatted));
  }

  void _stepOctet(int index, int delta) {
    _applyIp(_ip.stepOctet(index, delta));
  }

  void _setOctet(int index, int value) {
    final next = [..._ip.octets];
    next[index] = value.clamp(0, 255).toInt();
    _applyIp(NmapIpTarget(octets: next, mask: _ip.mask));
  }

  static String? _validateOctet(String raw) {
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed < 0 || parsed > 255) {
      return 'Octeto entre 0 y 255';
    }
    return null;
  }

  void _stepMask(int delta) {
    final current = _maskOptions.indexOf(_ip.mask);
    final next = (current + delta) % _maskOptions.length;
    _applyIp(_ip.withMask(_maskOptions[next]));
  }

  @override
  Widget build(BuildContext context) {
    final ip = _ip;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdExpansionPanel(
          title: 'Objetivo del escaneo',
          subtitle: ip.formatted,
          icon: Icons.my_location,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _IpSelector(
                ip: ip,
                onOctetStep: _stepOctet,
                onOctetChanged: _setOctet,
                onMaskStep: _stepMask,
              ),
              const SizedBox(height: DdSpacing.sm),
              DdText(
                ip.formatted,
                variant: DdTextVariant.mono,
                color: AppColors.textSecondary,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: DdSpacing.xs),
              DdText(
                'Mantén pulsadas las flechas para avanzar de forma continua. '
                'La máscara «sin /» equivale a un único host.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Ayuda',
          icon: Icons.help_outline,
          child: DdText(
            'El objetivo se ajusta con las flechas: 4 octetos y una máscara '
            'opcional. No hace falta teclado: tocá el valor de cada octeto '
            'para escribirlo directamente. Los nombres de host, rangos con '
            'guion y objetivos múltiples no se ofrecen en esta pantalla.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _IpSelector extends StatelessWidget {
  const _IpSelector({
    required this.ip,
    required this.onOctetStep,
    required this.onOctetChanged,
    required this.onMaskStep,
  });

  final NmapIpTarget ip;
  final void Function(int index, int delta) onOctetStep;
  final void Function(int index, int value) onOctetChanged;
  final ValueChanged<int> onMaskStep;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              flex: 4,
              child: DdText(
                'Dirección IP',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            const Expanded(
              child: DdText(
                'Máscara',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < 4; index++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DdSpacing.xs / 2,
                  ),
                  child: DdNumberSpinner(
                    display: '${ip.octets[index]}',
                    editValue: '${ip.octets[index]}',
                    label: 'octeto ${index + 1}',
                    buttonSize: 38,
                    repeatInterval: _ipRepeatInterval,
                    upKey: ValueKey<String>('nmap-octet-${index + 1}-up'),
                    downKey: ValueKey<String>('nmap-octet-${index + 1}-down'),
                    onStep: (delta) => onOctetStep(index, delta),
                    onValueSubmitted: (raw) {
                      final parsed = int.tryParse(raw);
                      if (parsed == null) return;
                      onOctetChanged(index, parsed);
                    },
                    validate: NmapTargetStep._validateOctet,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 3,
                  ),
                ),
              ),
            const SizedBox(width: DdSpacing.xs),
            Expanded(
              child: DdNumberSpinner(
                display: ip.mask == null ? 'sin /' : '/${ip.mask}',
                label: 'máscara',
                buttonSize: 38,
                repeatInterval: _ipRepeatInterval,
                upKey: const ValueKey<String>('nmap-mask-up'),
                downKey: const ValueKey<String>('nmap-mask-down'),
                onStep: onMaskStep,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
