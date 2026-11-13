import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_editable_value.dart';
import 'package:dry_devil/core/widgets/dd_repeat_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Compact vertical spinner: up arrow, value and down arrow.
///
/// [onStep] receives a signed delta. Tapping moves by one; holding accelerates
/// through [DdRepeatIconButton]. When [onValueSubmitted] is provided the value
/// box can also be edited by hand; otherwise it stays read-only.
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
    this.editValue,
    this.onValueSubmitted,
    this.validate,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
  });

  final String display;
  final ValueChanged<int> onStep;
  final String? label;
  final double buttonSize;

  /// Cadence between repeated steps while an arrow is held.
  final Duration repeatInterval;
  final Key? upKey;
  final Key? downKey;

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
          child: onValueSubmitted == null
              ? DdText(
                  display,
                  variant: DdTextVariant.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : DdEditableValue(
                  display: display,
                  editValue: editValue,
                  onValueSubmitted: onValueSubmitted,
                  validate: validate,
                  keyboardType: keyboardType ?? TextInputType.number,
                  inputFormatters: inputFormatters,
                  maxLength: maxLength,
                  variant: DdTextVariant.body,
                  textAlign: TextAlign.center,
                  semanticLabel: 'Editar $name',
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
