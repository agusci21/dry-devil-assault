import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Inline value used by numeric steppers and spinners.
///
/// In read mode it renders like [DdText], so it does not change the layout
/// height. Tapping the value mounts a compact [TextField] only when
/// [onValueSubmitted] is not null; otherwise the value is read-only and no text
/// field exists at rest.
///
/// The value is committed on [TextInputAction.done] or when focus is lost, never
/// on every keystroke. If [validate] returns an error, the text is reverted to
/// the previous value, [onValueSubmitted] is not called and the box flashes a
/// danger border.
final class DdEditableValue extends StatefulWidget {
  const DdEditableValue({
    super.key,
    required this.display,
    this.editValue,
    this.onValueSubmitted,
    this.validate,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
    this.textAlign = TextAlign.center,
    this.enabled = true,
    this.variant = DdTextVariant.mono,
    this.semanticLabel,
  });

  /// Value shown in read mode.
  final String display;

  /// Value loaded into the editor. Falls back to [display] when null.
  final String? editValue;

  /// Commit callback. When null the value is read-only.
  final ValueChanged<String>? onValueSubmitted;

  /// Returns an error message for an invalid value, or null when it is valid.
  final String? Function(String)? validate;

  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final TextAlign textAlign;
  final bool enabled;
  final DdTextVariant variant;
  final String? semanticLabel;

  @override
  State<DdEditableValue> createState() => _DdEditableValueState();
}

class _DdEditableValueState extends State<DdEditableValue> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late String _lastValue;
  bool _editing = false;
  String? _errorText;
  Timer? _errorTimer;

  bool get _isEditable => widget.enabled && widget.onValueSubmitted != null;

  @override
  void initState() {
    super.initState();
    _lastValue = widget.editValue ?? widget.display;
    _controller = TextEditingController(text: _lastValue);
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant DdEditableValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditable && _editing) {
      _editing = false;
      _focusNode.unfocus();
    }
    if (_editing || _focusNode.hasFocus) return;
    final next = widget.editValue ?? widget.display;
    if (next != _lastValue) {
      _lastValue = next;
      _controller.text = next;
    }
  }

  @override
  void dispose() {
    _errorTimer?.cancel();
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) return;
    if (_focusNode.hasFocus) {
      if (!_editing) setState(() => _editing = true);
      return;
    }
    if (_editing) _commit();
  }

  void _startEditing() {
    if (!_isEditable || _editing) return;
    _errorTimer?.cancel();
    final current = widget.editValue ?? widget.display;
    setState(() {
      _editing = true;
      _errorText = null;
      _lastValue = current;
      _controller.text = current;
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: current.length,
      );
    });
    _focusNode.requestFocus();
  }

  void _commit() {
    final value = _controller.text;
    final error = widget.validate?.call(value);
    if (error != null) {
      _revert(error);
      return;
    }
    final changed = value != _lastValue;
    setState(() {
      _editing = false;
      _errorText = null;
      _lastValue = value;
    });
    _focusNode.unfocus();
    if (changed) widget.onValueSubmitted?.call(value);
  }

  void _revert(String message) {
    _errorTimer?.cancel();
    setState(() {
      _editing = false;
      _errorText = message;
      _controller.text = _lastValue;
      _controller.selection = TextSelection.collapsed(
        offset: _lastValue.length,
      );
    });
    _focusNode.unfocus();
    _errorTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || _errorText == null) return;
      setState(() => _errorText = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) return _buildEditor(context);
    return _buildRead(context);
  }

  Widget _buildRead(BuildContext context) {
    Widget content = Center(
      child: DdText(
        widget.display,
        variant: widget.variant,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: widget.textAlign,
      ),
    );

    if (_isEditable) {
      content = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _startEditing,
          child: content,
        ),
      );
    }

    final label = widget.semanticLabel;
    if (label != null) {
      content = Semantics(
        label: label,
        button: _isEditable,
        onTap: _isEditable ? _startEditing : null,
        child: content,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded =
            constraints.hasBoundedWidth && constraints.hasBoundedHeight;
        Widget child = content;
        if (_errorText != null) {
          child = Stack(
            fit: bounded ? StackFit.expand : StackFit.loose,
            children: [
              content,
              if (bounded)
                Positioned.fill(child: IgnorePointer(child: _errorBorder())),
            ],
          );
        }
        return bounded ? SizedBox.expand(child: child) : child;
      },
    );
  }

  Widget _buildEditor(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      autofocus: true,
      enabled: widget.enabled,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      maxLength: widget.maxLength,
      textAlign: widget.textAlign,
      textInputAction: TextInputAction.done,
      style: _textStyle(context),
      cursorColor: AppColors.primary,
      onSubmitted: (_) => _commit(),
      decoration: const InputDecoration(
        isDense: true,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        counterText: '',
        contentPadding: EdgeInsets.symmetric(horizontal: DdSpacing.xs),
      ),
    );
  }

  Widget _errorBorder() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.danger, width: 1.5),
      ),
    );
  }

  TextStyle _textStyle(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final base = switch (widget.variant) {
      DdTextVariant.title =>
        compact ? DdTextStyles.compactTitle : DdTextStyles.title,
      DdTextVariant.heading =>
        compact ? DdTextStyles.compactHeading : DdTextStyles.heading,
      DdTextVariant.body =>
        compact ? DdTextStyles.compactBody : DdTextStyles.body,
      DdTextVariant.label =>
        compact ? DdTextStyles.compactLabel : DdTextStyles.label,
      DdTextVariant.caption =>
        compact ? DdTextStyles.compactCaption : DdTextStyles.caption,
      DdTextVariant.mono =>
        compact ? DdTextStyles.compactMono : DdTextStyles.mono,
    };
    return base.copyWith(color: AppColors.textPrimary);
  }
}
