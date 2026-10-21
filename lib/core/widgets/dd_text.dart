import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';

/// Text variant used by [DdText].
enum DdTextVariant { title, heading, body, label, caption, mono }

/// Generic text widget. Use it instead of raw [Text] so every label follows the
/// design system's typography.
final class DdText extends StatelessWidget {
  const DdText(
    this.text, {
    super.key,
    this.variant = DdTextVariant.body,
    this.color,
    this.textAlign,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  });

  final String text;
  final DdTextVariant variant;
  final Color? color;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow overflow;

  TextStyle _baseStyle({required bool compact}) => switch (variant) {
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

  @override
  Widget build(BuildContext context) {
    final base = _baseStyle(compact: DdLayout.isCompact(context));
    return Text(
      text,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      style: color == null ? base : base.copyWith(color: color),
    );
  }
}
