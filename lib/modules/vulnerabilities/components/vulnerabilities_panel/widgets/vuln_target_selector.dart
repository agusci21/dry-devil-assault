import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';

/// Cadencia reducida de los octetos, igual que el selector de Nmap.
const Duration _octetRepeatInterval = Duration(milliseconds: 240);

/// Selector IPv4 touch-first con cuatro [DdNumberSpinner].
///
/// Se usa tanto para el objetivo de detección como para el LHOST del callback
/// de explotación. El teclado es opcional: tocar el valor de un octeto abre su
/// edición directa, validada entre 0 y 255; no hay lápiz ni diálogo de
/// dirección completa.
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

  /// Parsea una IPv4 estricta y devuelve el texto normalizado `a.b.c.d`.
  ///
  /// Devuelve `null` si el texto no es una dirección completa con cuatro
  /// octetos entre 0 y 255.
  static String? tryFormat(String source) {
    return VulnTarget.tryParse(source)?.toNmapText();
  }

  static String? _validateOctet(String raw) {
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed < 0 || parsed > 255) {
      return 'Octeto entre 0 y 255';
    }
    return null;
  }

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
                      editValue: '${ip.octets[index]}',
                      label: 'octeto ${index + 1}',
                      buttonSize: 38,
                      repeatInterval: _octetRepeatInterval,
                      upKey: ValueKey<String>('vuln-octet-${index + 1}-up'),
                      downKey: ValueKey<String>('vuln-octet-${index + 1}-down'),
                      onStep: (delta) => _stepOctet(ip, index, delta),
                      onValueSubmitted: (raw) {
                        final parsed = int.tryParse(raw);
                        if (parsed == null) return;
                        _setOctet(ip, index, parsed);
                      },
                      validate: _validateOctet,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: 3,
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

  void _setOctet(VulnTarget target, int index, int value) {
    final next = [...target.octets];
    next[index] = value.clamp(0, 255).toInt();
    onChanged(VulnTarget(next));
  }
}
