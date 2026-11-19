import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Collapsible bordered panel used to keep the kiosk screen usable.
///
/// The header is always a large touch target; the body is only built when the
/// panel is expanded.
final class DdExpansionPanel extends StatefulWidget {
  const DdExpansionPanel({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.icon,
    this.actions,
    this.initiallyExpanded = false,
    this.onExpansionChanged,
    this.titleColor,
  });

  final String title;
  final Widget child;
  final String? subtitle;
  final IconData? icon;

  /// Optional controls rendered at the end of the header, before the
  /// expand/collapse chevron. They only receive taps themselves; the rest of
  /// the header still toggles the panel.
  final Widget? actions;

  final bool initiallyExpanded;
  final ValueChanged<bool>? onExpansionChanged;

  /// Optional semantic color for the title (port state, severity, …).
  final Color? titleColor;

  @override
  State<DdExpansionPanel> createState() => _DdExpansionPanelState();
}

class _DdExpansionPanelState extends State<DdExpansionPanel> {
  late bool _expanded = widget.initiallyExpanded;

  void _toggle() {
    setState(() => _expanded = !_expanded);
    widget.onExpansionChanged?.call(_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final padding = compact ? DdSpacing.sm : DdSpacing.md;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(compact ? 12 : 16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _toggle,
              borderRadius: BorderRadius.circular(compact ? 12 : 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: compact ? 40 : AppConstants.minTouchTarget,
                ),
                child: Padding(
                  padding: EdgeInsets.all(padding),
                  child: Row(
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, color: AppColors.primary, size: 20),
                        const SizedBox(width: DdSpacing.sm),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DdText(
                              widget.title,
                              variant: DdTextVariant.label,
                              color: widget.titleColor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (widget.subtitle != null)
                              DdText(
                                widget.subtitle!,
                                variant: DdTextVariant.caption,
                                color: AppColors.textSecondary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: DdSpacing.sm),
                      if (widget.actions != null) ...[
                        widget.actions!,
                        const SizedBox(width: DdSpacing.sm),
                      ],
                      Icon(
                        _expanded ? Icons.expand_less : Icons.expand_more,
                        color: AppColors.textSecondary,
                        size: compact ? 20 : 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: EdgeInsets.fromLTRB(padding, 0, padding, padding),
              child: widget.child,
            ),
        ],
      ),
    );
  }
}
