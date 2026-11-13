import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_editable_value.dart';
import 'package:dry_devil/core/widgets/dd_repeat_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Horizontal numeric control.
///
/// The minus and plus buttons support tap and hold-to-repeat with acceleration,
/// so the keyboard is never required. When [onValueSubmitted] is provided the
/// value box can also be edited by hand; otherwise it stays read-only.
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
    this.editValue,
    this.onValueSubmitted,
    this.validate,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
  });

  final String label;
  final String display;
  final ValueChanged<int> onStep;
  final Key? decrementKey;
  final Key? incrementKey;
  final double buttonSize;
  final double valueWidth;

  /// Value loaded into the manual editor. Falls back to [display].
  final String? editValue;

  /// Enables manual editing when not null.
  final ValueChanged<String>? onValueSubmitted;

  /// Validation shared by the manual editor.
  final String? Function(String)? validate;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;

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
          child: onValueSubmitted == null
              ? DdText(
                  display,
                  variant: DdTextVariant.mono,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                )
              : DdEditableValue(
                  display: display,
                  editValue: editValue,
                  onValueSubmitted: onValueSubmitted,
                  validate: validate,
                  keyboardType: keyboardType ?? TextInputType.number,
                  inputFormatters: inputFormatters,
                  maxLength: maxLength,
                  variant: DdTextVariant.mono,
                  textAlign: TextAlign.center,
                  semanticLabel: 'Editar $label',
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
