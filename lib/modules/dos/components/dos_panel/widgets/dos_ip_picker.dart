import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_number_spinner.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// IPv4 selector: four editable octet spinners.
///
/// Spinners use 36 px buttons, a deliberate exception to the 48 px touch
/// minimum so four octets plus separators fit the 480x320 LCD. Tapping an
/// octet's value edits that octet directly; there is no pencil button or
/// whole-address dialog.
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

  static final RegExp _strictPattern = RegExp(
    r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
  );

  /// Strict IPv4 parser: exactly four octets in `0..255`.
  ///
  /// Unlike [parse] it never clamps or falls back; returns the normalized
  /// `a.b.c.d` string or `null` when the input is not a full IPv4 address.
  static String? tryFormat(String source) {
    final match = _strictPattern.firstMatch(source.trim());
    if (match == null) return null;
    final octets = [
      for (var index = 1; index <= _octetCount; index++)
        int.parse(match.group(index)!),
    ];
    if (octets.any((octet) => octet < 0 || octet > 255)) return null;
    return format(octets);
  }

  static String format(List<int> octets) => octets.join('.');

  void _stepOctet(List<int> octets, int index, int delta) {
    final next = octets[index] + delta;
    octets[index] = next.clamp(0, 255).toInt();
    onChanged(format(octets));
  }

  void _setOctet(List<int> octets, int index, int value) {
    final next = [...octets];
    next[index] = value.clamp(0, 255).toInt();
    onChanged(format(next));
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
                    editValue: '${octets[index]}',
                    label: 'octeto ${index + 1} de $label',
                    buttonSize: _buttonSize,
                    repeatInterval: _repeatInterval,
                    onStep: (delta) => _stepOctet(octets, index, delta),
                    onValueSubmitted: (raw) {
                      final parsed = int.tryParse(raw);
                      if (parsed == null) return;
                      _setOctet(octets, index, parsed);
                    },
                    validate: _validateOctet,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 3,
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
