import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Touch-only IPv4 selector: four octet spinners.
///
/// Spinners use 36 px buttons, a deliberate exception to the 48 px touch
/// minimum so four octets plus separators fit the 480x320 LCD.
final class DosIpPicker extends StatelessWidget {
  const DosIpPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Dirección IP',
  });

  static const double _buttonSize = 36;

  /// Hold cadence for the octets: slower than the generic 80 ms repeat.
  static const Duration _repeatInterval = Duration(milliseconds: 240);

  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  static const int _octetCount = 4;

  /// Parses `a.b.c.d`, falling back to `0.0.0.0` for empty or partial input.
  static List<int> parse(String source) {
    final parts = source.trim().split('.');
    final octets = List<int>.filled(_octetCount, 0);
    if (parts.length != _octetCount) return octets;
    for (var index = 0; index < _octetCount; index++) {
      final parsed = int.tryParse(parts[index]);
      octets[index] = parsed == null ? 0 : parsed.clamp(0, 255).toInt();
    }
    return octets;
  }

  static String format(List<int> octets) => octets.join('.');

  void _stepOctet(List<int> octets, int index, int delta) {
    final next = octets[index] + delta;
    octets[index] = next.clamp(0, 255).toInt();
    onChanged(format(octets));
  }

  @override
  Widget build(BuildContext context) {
    final octets = parse(value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdText(
          label,
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: DdSpacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < _octetCount; index++) ...[
              if (index > 0) const _IpSeparator(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: DdNumberSpinner(
                    display: '${octets[index]}',
                    label: 'octeto ${index + 1} de $label',
                    buttonSize: _buttonSize,
                    repeatInterval: _repeatInterval,
                    onStep: (delta) => _stepOctet(octets, index, delta),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          format(octets),
          variant: DdTextVariant.mono,
          color: AppColors.textSecondary,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _IpSeparator extends StatelessWidget {
  const _IpSeparator();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: DosIpPicker._buttonSize * 3 + 4,
      child: Center(
        child: DdText(
          '.',
          variant: DdTextVariant.body,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
