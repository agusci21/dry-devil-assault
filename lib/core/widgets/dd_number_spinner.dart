import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_repeat_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Compact vertical spinner: up arrow, value and down arrow.
///
/// [onStep] receives a signed delta. Tapping moves by one; holding accelerates
/// through [DdRepeatIconButton].
final class DdNumberSpinner extends StatelessWidget {
  const DdNumberSpinner({
    super.key,
    required this.display,
    required this.onStep,
    this.label,
    this.buttonSize = 38,
    this.repeatInterval = const Duration(milliseconds: 80),
    this.upKey,
    this.downKey,
  });

  final String display;
  final ValueChanged<int> onStep;
  final String? label;
  final double buttonSize;

  /// Cadence between repeated steps while an arrow is held.
  final Duration repeatInterval;
  final Key? upKey;
  final Key? downKey;

  @override
  Widget build(BuildContext context) {
    final name = label ?? 'valor';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: DdRepeatIconButton(
            key: upKey,
            icon: Icons.keyboard_arrow_up,
            size: buttonSize,
            repeatInterval: repeatInterval,
            semanticLabel: 'Aumentar $name',
            onPressed: () => onStep(1),
            onRepeat: onStep,
          ),
        ),
        const SizedBox(height: 2),
        Container(
          height: buttonSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: DdText(
            display,
            variant: DdTextVariant.body,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 2),
        Center(
          child: DdRepeatIconButton(
            key: downKey,
            icon: Icons.keyboard_arrow_down,
            size: buttonSize,
            repeatInterval: repeatInterval,
            semanticLabel: 'Disminuir $name',
            onPressed: () => onStep(-1),
            onRepeat: (step) => onStep(-step),
          ),
        ),
      ],
    );
  }
}
