import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';

/// Dark, touch-friendly text field used by configuration forms.
///
/// It owns its controller, but accepts an [initialValue] that is applied when
/// it changes externally (for example after a reset or a preset selection).
final class DdTextField extends StatefulWidget {
  const DdTextField({
    super.key,
    required this.label,
    this.initialValue = '',
    this.hint,
    this.helper,
    this.onChanged,
    this.keyboardType,
    this.maxLines = 1,
    this.enabled = true,
    this.textInputAction,
  });

  final String label;
  final String initialValue;
  final String? hint;
  final String? helper;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool enabled;
  final TextInputAction? textInputAction;

  @override
  State<DdTextField> createState() => _DdTextFieldState();
}

class _DdTextFieldState extends State<DdTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );
  late final FocusNode _focusNode = FocusNode();

  @override
  void didUpdateWidget(covariant DdTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue &&
        widget.initialValue != _controller.text &&
        !_focusNode.hasFocus) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final style = (compact ? DdTextStyles.compactBody : DdTextStyles.body)
        .copyWith(color: AppColors.textPrimary);

    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      enabled: widget.enabled,
      keyboardType: widget.keyboardType,
      maxLines: widget.maxLines,
      textInputAction: widget.textInputAction,
      style: style,
      cursorColor: AppColors.primary,
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        helperText: widget.helper,
        helperMaxLines: 2,
        labelStyle: (compact ? DdTextStyles.compactLabel : DdTextStyles.label)
            .copyWith(color: AppColors.textSecondary),
        hintStyle: (compact ? DdTextStyles.compactBody : DdTextStyles.body)
            .copyWith(color: AppColors.textSecondary.withValues(alpha: 0.7)),
        helperStyle:
            (compact ? DdTextStyles.compactCaption : DdTextStyles.caption)
                .copyWith(color: AppColors.textSecondary),
        filled: true,
        fillColor: AppColors.surfaceAlt,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DdSpacing.sm + DdSpacing.xs,
          vertical: DdSpacing.sm + DdSpacing.xs,
        ),
        constraints: const BoxConstraints(
          minHeight: AppConstants.minTouchTarget,
        ),
        border: _border(AppColors.border),
        enabledBorder: _border(AppColors.border),
        focusedBorder: _border(AppColors.primary),
        disabledBorder: _border(AppColors.border.withValues(alpha: 0.4)),
      ),
    );
  }

  OutlineInputBorder _border(Color color) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color),
    );
  }
}
