import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';

/// Cadencia reducida de los octetos, igual que el selector de Nmap.
const Duration _octetRepeatInterval = Duration(milliseconds: 240);

/// Selector IPv4 100 % táctil con cuatro [DdNumberSpinner].
///
/// Se usa tanto para el objetivo de detección como para el LHOST del callback
/// de explotación. No ofrece teclado ni nombres de host.
final class VulnTargetSelector extends StatelessWidget {
  const VulnTargetSelector({
    super.key,
    required this.target,
    required this.onChanged,
    this.label = 'Dirección IP',
    this.helpText =
        'Mantén pulsadas las flechas para avanzar de forma continua. '
        'Cada octeto va de 0 a 255.',
    this.enabled = true,
  });

  final VulnTarget target;
  final ValueChanged<VulnTarget> onChanged;
  final String label;
  final String helpText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final valid = target.isValid;
    final ip = valid ? target : VulnTarget.defaultTarget;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(
          label,
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: DdSpacing.xs),
        IgnorePointer(
          ignoring: !enabled,
          child: Row(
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
                      label: 'octeto ${index + 1}',
                      buttonSize: 38,
                      repeatInterval: _octetRepeatInterval,
                      upKey: ValueKey<String>('vuln-octet-${index + 1}-up'),
                      downKey: ValueKey<String>('vuln-octet-${index + 1}-down'),
                      onStep: (delta) => _stepOctet(ip, index, delta),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdText(
          ip.toNmapText(),
          variant: DdTextVariant.mono,
          color: AppColors.textSecondary,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          helpText,
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        if (!valid) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdAlert(
            message: 'La dirección no es válida: revisá los cuatro octetos.',
          ),
        ],
      ],
    );
  }

  void _stepOctet(VulnTarget target, int index, int delta) {
    final next = [...target.octets];
    next[index] = (next[index] + delta) % 256;
    onChanged(VulnTarget(next));
  }
}
