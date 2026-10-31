import 'dart:async';

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Button that only fires [onHold] after being held for [holdDuration].
///
/// Used for irreversible actions (e.g. starting the Bettercap plan engine): a
/// plain tap never triggers [onHold]. Releasing early or dragging out of the
/// button cancels the pending action. Once a hold fires, the button has to be
/// pressed and held again for a new cycle.
final class DdHoldButton extends StatefulWidget {
  const DdHoldButton({
    super.key,
    required this.label,
    required this.onHold,
    this.holdDuration = const Duration(milliseconds: 1500),
    this.icon,
    this.danger = false,
    this.enabled = true,
    this.holdKey,
  });

  /// Visible label.
  final String label;

  /// Called once when the hold completes.
  final VoidCallback onHold;

  /// Time the button must be held before [onHold] fires.
  final Duration holdDuration;

  /// Optional leading icon.
  final IconData? icon;

  /// Uses the danger palette.
  final bool danger;

  /// Whether the button reacts to touch at all.
  final bool enabled;

  /// Optional key applied to the gesture surface, so tests (and callers that
  /// need to target it) can locate the exact area that must be held.
  final Key? holdKey;

  @override
  State<DdHoldButton> createState() => _DdHoldButtonState();
}

class _DdHoldButtonState extends State<DdHoldButton>
    with SingleTickerProviderStateMixin {
  static const double _radius = 12;
  static const double _progressHeight = 4;

  late final AnimationController _controller;
  Timer? _holdTimer;
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    );
  }

  @override
  void didUpdateWidget(covariant DdHoldButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.holdDuration != oldWidget.holdDuration) {
      _controller.duration = widget.holdDuration;
      _stopHold();
    }
    if (!widget.enabled && oldWidget.enabled) {
      // No se puede tocar el controller durante el build del padre: el
      // AnimatedBuilder que lo escucha ya está construyéndose.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _stopHold();
      });
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _handleDown(PointerDownEvent event) {
    if (!mounted || !widget.enabled || _holding) return;
    _holding = true;
    _holdTimer?.cancel();
    _holdTimer = Timer(widget.holdDuration, _completeHold);
    _controller.forward(from: 0);
  }

  void _handleMove(PointerMoveEvent event) {
    if (!mounted || !_holding) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;
    if (!renderObject.size.contains(event.localPosition)) _stopHold();
  }

  void _handleUp(PointerUpEvent event) => _stopHold();

  void _handleCancel(PointerCancelEvent event) => _stopHold();

  void _stopHold() {
    if (!mounted) return;
    _holdTimer?.cancel();
    _holdTimer = null;
    _holding = false;
    _controller.reset();
  }

  void _completeHold() {
    if (!mounted || !_holding) return;
    _holding = false;
    widget.onHold();
  }

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final iconSize = compact ? 20.0 : 24.0;
    final horizontalPadding = compact ? DdSpacing.sm : DdSpacing.md;
    final foreground = widget.danger
        ? AppColors.onDanger
        : widget.enabled
        ? AppColors.textPrimary
        : AppColors.textSecondary.withValues(alpha: 0.5);
    final baseColor = widget.danger ? AppColors.danger : AppColors.surfaceAlt;
    final background = baseColor.withValues(alpha: widget.enabled ? 1 : 0.4);
    final progressColor = widget.danger
        ? AppColors.onDanger
        : AppColors.primary;

    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      excludeSemantics: true,
      child: SizedBox(
        height: AppConstants.minTouchTarget,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(_radius),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                key: widget.holdKey,
                behavior: HitTestBehavior.opaque,
                onPointerDown: widget.enabled ? _handleDown : null,
                onPointerMove: widget.enabled ? _handleMove : null,
                onPointerUp: widget.enabled ? _handleUp : null,
                onPointerCancel: widget.enabled ? _handleCancel : null,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                  child: Row(
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, color: foreground, size: iconSize),
                        const SizedBox(width: DdSpacing.sm),
                      ],
                      Expanded(
                        child: DdText(
                          widget.label,
                          variant: compact
                              ? DdTextVariant.label
                              : DdTextVariant.body,
                          color: foreground,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _progressHeight,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _controller.value,
                      heightFactor: 1,
                      child: child,
                    ),
                    child: ColoredBox(color: progressColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
