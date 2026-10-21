import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';

import 'nmap_choice_list.dart';

/// Multi-choice grid of large touch buttons.
final class NmapMultiChoice<T> extends StatelessWidget {
  const NmapMultiChoice({
    super.key,
    required this.choices,
    required this.values,
    required this.onToggle,
  });

  final List<NmapChoice<T>> choices;
  final Set<T> values;
  final void Function(T value, bool selected) onToggle;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 300;
        final itemWidth = twoColumns
            ? (constraints.maxWidth - DdSpacing.sm) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: DdSpacing.sm,
          runSpacing: DdSpacing.sm,
          children: [
            for (final choice in choices)
              SizedBox(
                width: itemWidth,
                child: DdButton(
                  label: choice.label,
                  dense: true,
                  selected: values.contains(choice.value),
                  icon: values.contains(choice.value)
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                  onPressed: () =>
                      onToggle(choice.value, !values.contains(choice.value)),
                ),
              ),
          ],
        );
      },
    );
  }
}
