import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Touch-only MAC selector: six hexadecimal byte spinners.
///
/// Spinners use 32 px buttons so the six bytes and their separators fit on the
/// 480x320 LCD. The value is always emitted as `aa:bb:cc:dd:ee:ff`.
final class DosMacPicker extends StatelessWidget {
  const DosMacPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Dirección MAC',
  });

  static const double _buttonSize = 32;

  static const Duration _repeatInterval = Duration(milliseconds: 240);

  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  static const int _byteCount = 6;

  static List<int> parse(String source) {
    final parts = source.trim().split(':');
    final bytes = List<int>.filled(_byteCount, 0);
    if (parts.length != _byteCount) return bytes;
    for (var index = 0; index < _byteCount; index++) {
      final parsed = int.tryParse(parts[index], radix: 16);
      bytes[index] = parsed == null ? 0 : parsed.clamp(0, 255).toInt();
    }
    return bytes;
  }

  static String _hex(int byte) => byte.toRadixString(16).padLeft(2, '0');

  static String format(List<int> bytes) => bytes.map(_hex).join(':');

  void _stepByte(List<int> bytes, int index, int delta) {
    final next = bytes[index] + delta;
    bytes[index] = next.clamp(0, 255).toInt();
    onChanged(format(bytes));
  }

  @override
  Widget build(BuildContext context) {
    final bytes = parse(value);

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
            for (var index = 0; index < _byteCount; index++) ...[
              if (index > 0) const _MacSeparator(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: DdNumberSpinner(
                    display: _hex(bytes[index]),
                    label: 'byte ${index + 1} de $label',
                    buttonSize: _buttonSize,
                    repeatInterval: _repeatInterval,
                    onStep: (delta) => _stepByte(bytes, index, delta),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          format(bytes),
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

class _MacSeparator extends StatelessWidget {
  const _MacSeparator();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: DosMacPicker._buttonSize * 3 + 4,
      child: Center(
        child: DdText(
          ':',
          variant: DdTextVariant.body,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
