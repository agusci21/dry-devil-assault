import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// MAC selector: six editable hexadecimal byte spinners.
///
/// Spinners use 36 px buttons so the six bytes and their separators fit on the
/// 480x320 LCD. The value is always emitted as `aa:bb:cc:dd:ee:ff`. Tapping a
/// byte's value edits that byte directly; there is no pencil button or
/// whole-address dialog.
final class DosMacPicker extends StatelessWidget {
  const DosMacPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Dirección MAC',
  });

  static const double _buttonSize = 36;

  static const Duration _repeatInterval = Duration(milliseconds: 240);

  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  static const int _byteCount = 6;

  static final RegExp _strictPattern = RegExp(
    r'^([0-9a-fA-F]{1,2}):([0-9a-fA-F]{1,2}):([0-9a-fA-F]{1,2}):'
    r'([0-9a-fA-F]{1,2}):([0-9a-fA-F]{1,2}):([0-9a-fA-F]{1,2})$',
  );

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

  /// Parsea una MAC estricta de seis grupos hex separados por `:`.
  ///
  /// Cada grupo acepta uno o dos dígitos; el resultado se normaliza a dos
  /// dígitos en minúscula. Devuelve `null` cuando la entrada no es una MAC
  /// completa.
  static String? tryFormat(String source) {
    final match = _strictPattern.firstMatch(source.trim());
    if (match == null) return null;
    final bytes = [
      for (var index = 1; index <= _byteCount; index++)
        int.parse(match.group(index)!, radix: 16),
    ];
    return format(bytes);
  }

  static String _hex(int byte) => byte.toRadixString(16).padLeft(2, '0');

  static String format(List<int> bytes) => bytes.map(_hex).join(':');

  static final RegExp _hexPattern = RegExp(r'^[0-9a-fA-F]{1,2}$');

  static String? _validateByte(String raw) {
    if (!_hexPattern.hasMatch(raw)) {
      return 'Byte hex de 1–2 dígitos';
    }
    final parsed = int.tryParse(raw, radix: 16);
    if (parsed == null || parsed < 0 || parsed > 255) {
      return 'Byte entre 00 y ff';
    }
    return null;
  }

  void _setByte(List<int> bytes, int index, int value) {
    final next = [...bytes];
    next[index] = value.clamp(0, 255).toInt();
    onChanged(format(next));
  }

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
                    editValue: _hex(bytes[index]),
                    label: 'byte ${index + 1} de $label',
                    buttonSize: _buttonSize,
                    repeatInterval: _repeatInterval,
                    onStep: (delta) => _stepByte(bytes, index, delta),
                    onValueSubmitted: (raw) {
                      final parsed = int.tryParse(raw, radix: 16);
                      if (parsed == null) return;
                      _setByte(bytes, index, parsed);
                    },
                    validate: _validateByte,
                    keyboardType: TextInputType.text,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
                    ],
                    maxLength: 2,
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
