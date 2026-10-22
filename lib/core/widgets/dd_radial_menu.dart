import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';

/// One action inside a [DdRadialMenu].
final class DdRadialAction {
  const DdRadialAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final bool danger;
}

/// Full-screen scrim with a quarter-circle action menu anchored to the
/// top-right corner.
///
/// The trigger button lives in the app bar; when the menu opens, this widget
/// covers the surface and renders the related actions as large circular
/// buttons. The center button becomes an `X` that closes the menu. Tapping the
/// scrim also closes it.
final class DdRadialMenu extends StatelessWidget {
  const DdRadialMenu({
    super.key,
    required this.actions,
    required this.onClose,
    this.buttonSize = 48,
  });

  final List<DdRadialAction> actions;
  final VoidCallback onClose;
  final double buttonSize;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final safe = media.padding;
    final anchor = Offset(
      media.size.width - safe.right - DdSpacing.sm - buttonSize / 2,
      safe.top + DdSpacing.sm + buttonSize / 2,
    );
    final radius = _radiusFor(actions.length);
    final positions = <Offset>[
      for (var index = 0; index < actions.length; index++)
        anchor +
            Offset.fromDirection(
              actions.length == 1
                  ? math.pi * 0.75
                  : math.pi - (math.pi / 2) * index / (actions.length - 1),
              radius,
            ),
    ];

    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            button: true,
            label: 'Cerrar menú de acciones',
            child: GestureDetector(
              key: const ValueKey('dd-radial-menu-scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
            ),
          ),
        ),
        for (var index = 0; index < actions.length; index++)
          Positioned(
            left: positions[index].dx - buttonSize / 2,
            top: positions[index].dy - buttonSize / 2,
            child: _RadialActionButton(
              action: actions[index],
              size: buttonSize,
              onClose: onClose,
            ),
          ),
        Positioned(
          left: anchor.dx - buttonSize / 2,
          top: anchor.dy - buttonSize / 2,
          child: Semantics(
            button: true,
            label: 'Cerrar menú de acciones',
            child: DdIconButton(
              icon: Icons.close,
              size: buttonSize,
              selected: true,
              onPressed: onClose,
            ),
          ),
        ),
      ],
    );
  }

  double _radiusFor(int count) {
    if (count <= 1) return buttonSize * 2;
    final step = (math.pi / 2) / (count - 1);
    final minimumChord = buttonSize + DdSpacing.xs;
    return math.max(buttonSize * 2, minimumChord / (2 * math.sin(step / 2)));
  }
}

class _RadialActionButton extends StatelessWidget {
  const _RadialActionButton({
    required this.action,
    required this.size,
    required this.onClose,
  });

  final DdRadialAction action;
  final double size;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final onPressed = action.onPressed;
    return Semantics(
      button: true,
      selected: action.selected,
      label: action.label,
      child: DdIconButton(
        icon: action.icon,
        size: size,
        selected: action.selected,
        danger: action.danger,
        onPressed: onPressed == null
            ? null
            : () {
                onClose();
                onPressed();
              },
      ),
    );
  }
}
