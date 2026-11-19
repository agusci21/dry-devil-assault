import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    this.onSubmitted,
    this.autofocus = false,
    this.textAlign = TextAlign.start,
    this.inputFormatters,
    this.maxLength,
    this.errorText,
    this.selectAllOnFocus = false,
    this.obscureText = false,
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
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final TextAlign textAlign;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final String? errorText;

  /// Selects the whole content when the field gains focus.
  final bool selectAllOnFocus;

  /// Hides the typed value (passphrases and tokens). The caller owns the
  /// visible/hidden toggle; this widget only forwards the flag.
  final bool obscureText;

  @override
  State<DdTextField> createState() => _DdTextFieldState();
}

class _DdTextFieldState extends State<DdTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );
  late final FocusNode _focusNode = FocusNode()..addListener(_handleFocus);
  bool _selectedOnFocus = false;

  void _handleFocus() {
    if (_focusNode.hasFocus) {
      if (widget.selectAllOnFocus && !_selectedOnFocus) {
        _selectedOnFocus = true;
        final length = _controller.text.length;
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: length,
        );
      }
      return;
    }
    _selectedOnFocus = false;
  }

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
      autofocus: widget.autofocus,
      keyboardType: widget.keyboardType,
      maxLines: widget.maxLines,
      maxLength: widget.maxLength,
      obscureText: widget.obscureText,
      textAlign: widget.textAlign,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.textInputAction,
      style: style,
      cursorColor: AppColors.primary,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        helperText: widget.helper,
        errorText: widget.errorText,
        helperMaxLines: 2,
        labelStyle: (compact ? DdTextStyles.compactLabel : DdTextStyles.label)
            .copyWith(color: AppColors.textSecondary),
        hintStyle: (compact ? DdTextStyles.compactBody : DdTextStyles.body)
            .copyWith(color: AppColors.textSecondary.withValues(alpha: 0.7)),
        helperStyle:
            (compact ? DdTextStyles.compactCaption : DdTextStyles.caption)
                .copyWith(color: AppColors.textSecondary),
        counterStyle:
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
