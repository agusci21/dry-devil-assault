import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/core/widgets/dd_number_stepper.dart';

/// Numeric stepper bound to one of the string-based numeric fields of
/// [NmapScanConfig].
///
/// Empty values can mean "Auto"/"Sin límite" ([nullable]) or fall back to a
/// sensible default. Holding the buttons accelerates via [DdNumberStepper],
/// and tapping the value box lets the operator type the number with the same
/// validation. Out-of-range input is rejected, never clamped silently.
final class NmapNumberStepper extends StatelessWidget {
  const NmapNumberStepper({
    super.key,
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    this.step = 1,
    this.nullable = true,
    this.fallback,
    this.autoLabel = 'Auto',
  });

  final String id;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final int min;
  final int max;
  final int step;
  final bool nullable;
  final int? fallback;
  final String autoLabel;

  int? get _parsed => int.tryParse(value.trim());

  int get _displayValue => _parsed ?? fallback ?? min;

  String get _display {
    if (_parsed == null && nullable) return autoLabel;
    return '$_displayValue';
  }

  void _step(int delta) {
    final current = _parsed;
    int? next;

    if (current == null) {
      if (nullable) {
        next = delta > 0 ? min : null;
      } else {
        final start = fallback ?? min;
        next = start + delta * step;
      }
    } else {
      next = current + delta * step;
      if (next < min) {
        next = nullable ? null : min;
      } else if (next > max) {
        next = max;
      }
    }

    if (next == current) return;
    onChanged(next?.toString() ?? '');
  }

  String? _validate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return nullable ? null : 'Introduce un número entre $min y $max';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) return 'Número inválido';
    if (parsed < min || parsed > max) {
      return 'Rango permitido: $min–$max';
    }
    return null;
  }

  void _submit(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (nullable) onChanged('');
      return;
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < min || parsed > max) return;
    onChanged(parsed.toString());
  }

  @override
  Widget build(BuildContext context) {
    return DdNumberStepper(
      label: label,
      display: _display,
      editValue: _parsed?.toString() ?? '',
      decrementKey: ValueKey<String>('nmap-$id-dec'),
      incrementKey: ValueKey<String>('nmap-$id-inc'),
      onStep: _step,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      validate: _validate,
      onValueSubmitted: _submit,
    );
  }
}
