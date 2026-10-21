import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_repeat_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Horizontal touch-only numeric control.
///
/// The minus and plus buttons support tap and hold-to-repeat with acceleration,
/// so no keyboard or text field is needed.
final class DdNumberStepper extends StatelessWidget {
  const DdNumberStepper({
    super.key,
    required this.label,
    required this.display,
    required this.onStep,
    this.decrementKey,
    this.incrementKey,
    this.buttonSize = 40,
    this.valueWidth = 80,
  });

  final String label;
  final String display;
  final ValueChanged<int> onStep;
  final Key? decrementKey;
  final Key? incrementKey;
  final double buttonSize;
  final double valueWidth;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DdText(
            label,
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: DdSpacing.sm),
        DdRepeatIconButton(
          key: decrementKey,
          icon: Icons.remove,
          size: buttonSize,
          semanticLabel: 'Disminuir $label',
          onPressed: () => onStep(-1),
          onRepeat: (step) => onStep(-step),
        ),
        const SizedBox(width: DdSpacing.xs),
        Container(
          width: valueWidth,
          height: buttonSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: DdText(
            display,
            variant: DdTextVariant.mono,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(width: DdSpacing.xs),
        DdRepeatIconButton(
          key: incrementKey,
          icon: Icons.add,
          size: buttonSize,
          semanticLabel: 'Aumentar $label',
          onPressed: () => onStep(1),
          onRepeat: onStep,
        ),
      ],
    );
  }
}
