import 'package:flutter/material.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';

/// Checkbox-like large touch button used for boolean options.
final class NmapToggleButton extends StatelessWidget {
  const NmapToggleButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return DdButton(
      label: label,
      dense: true,
      selected: selected,
      icon: selected ? Icons.check_box : Icons.check_box_outline_blank,
      onPressed: onPressed,
    );
  }
}
