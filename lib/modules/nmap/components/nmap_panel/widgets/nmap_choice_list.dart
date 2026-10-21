import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';

/// One option of a single-choice list.
final class NmapChoice<T> {
  const NmapChoice({
    required this.value,
    required this.label,
    this.description,
  });

  final T value;
  final String label;
  final String? description;
}

/// Vertical single-choice list built from large touch buttons.
final class NmapChoiceList<T> extends StatelessWidget {
  const NmapChoiceList({
    super.key,
    required this.choices,
    required this.value,
    required this.onChanged,
  });

  final List<NmapChoice<T>> choices;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in choices)
          Padding(
            padding: const EdgeInsets.only(bottom: DdSpacing.sm),
            child: DdButton(
              label: choice.label,
              dense: true,
              selected: choice.value == value,
              icon: choice.value == value
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              onPressed: () => onChanged(choice.value),
            ),
          ),
      ],
    );
  }
}
