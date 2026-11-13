import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// One option of a [DosChoiceList].
final class DosChoice<T> {
  const DosChoice({required this.value, required this.label, this.description});

  final T value;
  final String label;
  final String? description;
}

/// Vertical single-choice list built from large touch buttons.
///
/// Mirrors the Nmap choice list but keeps its own type so the DoS panel does
/// not depend on the Nmap module.
final class DosChoiceList<T> extends StatelessWidget {
  const DosChoiceList({
    super.key,
    required this.choices,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final List<DosChoice<T>> choices;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in choices)
          Padding(
            padding: const EdgeInsets.only(bottom: DdSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DdButton(
                  label: choice.label,
                  dense: true,
                  selected: choice.value == value,
                  icon: choice.value == value
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  onPressed: enabled ? () => onChanged(choice.value) : null,
                ),
                if (choice.description != null)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: DdSpacing.sm,
                      top: DdSpacing.xs,
                    ),
                    child: DdText(
                      choice.description!,
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
