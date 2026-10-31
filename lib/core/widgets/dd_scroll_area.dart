import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';

/// Vertically scrollable area with a visible scrollbar and permanent scroll
/// buttons.
///
/// Touch drag and the mouse wheel are intentionally enabled. The buttons are
/// an accessibility and kiosk requirement: every scroll surface must be
/// operable without a precise gesture.
final class DdScrollArea extends StatefulWidget {
  const DdScrollArea({
    super.key,
    required this.child,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.buttonSize = AppConstants.minTouchTarget,
    this.hideControlsWhenNotScrollable = false,
  });

  /// Fraction of the viewport advanced by each scroll-button press.
  ///
  /// One third of the previous 0.8 step. Button presses only advance the
  /// viewport (they do not anchor a selection), so a smaller step keeps
  /// navigation precise instead of jumping almost a full screen.
  static const double buttonStepFraction = 0.8 / 3;

  final Widget child;

  /// Optional external controller. When omitted the widget owns its own.
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;
  final double buttonSize;

  /// Oculta la barra y los botones cuando el contenido cabe entero.
  ///
  /// La vista sigue usando un `SingleChildScrollView` para medir el contenido,
  /// pero sin controles visibles si no hay overflow. Al crecer el contenido
  /// (por ejemplo, al mostrar interfaces virtuales) reaparecen solos.
  final bool hideControlsWhenNotScrollable;

  @override
  State<DdScrollArea> createState() => _DdScrollAreaState();
}

class _DdScrollAreaState extends State<DdScrollArea> {
  late final ScrollController _controller =
      widget.controller ?? ScrollController();
  late final bool _ownsController = widget.controller == null;
  double? _lastMaxScrollExtent;
  double? _lastViewportDimension;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
    // First layout attaches the controller; refresh the button enabled state.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_handleScroll);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (mounted) setState(() {});
  }

  bool get _hasPosition => _controller.hasClients;

  bool get _canScrollUp =>
      _hasPosition && _controller.offset > _controller.position.minScrollExtent;

  bool get _canScrollDown =>
      _hasPosition && _controller.offset < _controller.position.maxScrollExtent;

  void _scrollBy(double fraction) {
    if (!_hasPosition) return;
    final position = _controller.position;
    final target = (_controller.offset + position.viewportDimension * fraction)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasOverflow =
        _lastMaxScrollExtent != null && _lastMaxScrollExtent! > 0;
    final showControls = !widget.hideControlsWhenNotScrollable || hasOverflow;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              if (!_controller.hasClients) return false;
              final position = _controller.position;
              if (_lastMaxScrollExtent == position.maxScrollExtent &&
                  _lastViewportDimension == position.viewportDimension) {
                return false;
              }
              _lastMaxScrollExtent = position.maxScrollExtent;
              _lastViewportDimension = position.viewportDimension;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() {});
              });
              return false;
            },
            child: Scrollbar(
              controller: _controller,
              thumbVisibility: showControls,
              child: SingleChildScrollView(
                controller: _controller,
                padding: widget.padding,
                child: widget.child,
              ),
            ),
          ),
        ),
        if (showControls) ...[
          const SizedBox(width: DdSpacing.sm),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Semantics(
                button: true,
                label: 'Desplazar hacia arriba',
                child: DdIconButton(
                  icon: Icons.keyboard_arrow_up,
                  size: widget.buttonSize,
                  onPressed: _canScrollUp
                      ? () => _scrollBy(-DdScrollArea.buttonStepFraction)
                      : null,
                ),
              ),
              const SizedBox(height: DdSpacing.sm),
              Semantics(
                button: true,
                label: 'Desplazar hacia abajo',
                child: DdIconButton(
                  icon: Icons.keyboard_arrow_down,
                  size: widget.buttonSize,
                  onPressed: _canScrollDown
                      ? () => _scrollBy(DdScrollArea.buttonStepFraction)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
