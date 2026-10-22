import 'dart:async';

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';

/// Icon button that repeats while the pointer is held down.
///
/// A short tap invokes [onPressed] once. Holding for 350 ms starts repeating
/// and accelerates: the first ticks move by 1, then by 5, then by 10. Moving
/// the pointer more than a few pixels cancels the gesture so it does not
/// interfere with scrolling. [repeatInterval] controls the repeat cadence.
final class DdRepeatIconButton extends StatefulWidget {
  const DdRepeatIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.onRepeat,
    this.size = 40,
    this.repeatInterval = const Duration(milliseconds: 80),
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final ValueChanged<int>? onRepeat;
  final double size;

  /// Cadence between repeated steps while the pointer is held.
  final Duration repeatInterval;
  final String? semanticLabel;

  @override
  State<DdRepeatIconButton> createState() => _DdRepeatIconButtonState();
}

class _DdRepeatIconButtonState extends State<DdRepeatIconButton> {
  Timer? _holdTimer;
  Timer? _repeatTimer;
  bool _pressed = false;
  bool _repeated = false;
  int _ticks = 0;
  Offset? _downPosition;

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  void _cancelTimers() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_pressed) return;
    _downPosition = event.position;
    _pressed = true;
    _repeated = false;
    _ticks = 0;
    _holdTimer = Timer(const Duration(milliseconds: 350), _startRepeating);
    setState(() {});
  }

  void _startRepeating() {
    if (!mounted || !_pressed) return;
    _repeated = true;
    _repeatOnce();
    _repeatTimer = Timer.periodic(widget.repeatInterval, (_) => _repeatOnce());
  }

  void _repeatOnce() {
    if (!mounted || !_pressed) return;
    _ticks++;
    final step = _ticks <= 6
        ? 1
        : _ticks <= 18
        ? 5
        : 10;
    final repeat = widget.onRepeat;
    if (repeat != null) {
      repeat(step);
    } else {
      widget.onPressed();
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (!_pressed) return;
    final shouldTap = !_repeated;
    _cancelTimers();
    _pressed = false;
    _downPosition = null;
    if (mounted) setState(() {});
    if (shouldTap) widget.onPressed();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (!_pressed) return;
    _cancelTimers();
    _pressed = false;
    _downPosition = null;
    if (mounted) setState(() {});
  }

  void _onPointerMove(PointerMoveEvent event) {
    final down = _downPosition;
    if (!_pressed || down == null) return;
    if ((event.position - down).distance > 12) {
      _cancelTimers();
      _pressed = false;
      _downPosition = null;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final background = _pressed ? AppColors.primary : AppColors.surfaceAlt;
    final foreground = _pressed ? AppColors.onPrimary : AppColors.textPrimary;

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      onTap: widget.onPressed,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        onPointerMove: _onPointerMove,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(widget.icon, color: foreground, size: widget.size * 0.55),
        ),
      ),
    );
  }
}
