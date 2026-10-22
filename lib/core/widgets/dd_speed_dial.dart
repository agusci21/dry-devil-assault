import 'package:flutter/material.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';

/// One action inside a [DdSpeedDial].
final class DdSpeedDialAction {
  const DdSpeedDialAction({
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

/// Speed dial anchored to an existing control (the app-bar actions button).
///
/// The trigger lives in place and morphs into an `X` while the dial is open.
/// Actions unfold downwards without a full-screen scrim, so the underlying
/// screen stays visible and the control never looks like a popup.
final class DdSpeedDial extends StatelessWidget {
  const DdSpeedDial({
    super.key,
    required this.actions,
    this.icon = Icons.apps,
    this.openIcon = Icons.close,
    this.size = 40,
    this.badge = false,
    this.openCloseDial,
  });

  final List<DdSpeedDialAction> actions;
  final IconData icon;
  final IconData openIcon;
  final double size;

  /// Shows the small saved-to-history cloud badge over the trigger.
  final bool badge;

  /// Optional external switch used to close the dial programmatically.
  final ValueNotifier<bool>? openCloseDial;

  @override
  Widget build(BuildContext context) {
    return SpeedDial(
      openCloseDial: openCloseDial,
      direction: SpeedDialDirection.down,
      renderOverlay: false,
      useRotationAnimation: false,
      buttonSize: Size.square(size),
      childrenButtonSize: const Size.square(AppConstants.minTouchTarget),
      spacing: DdSpacing.xs,
      spaceBetweenChildren: DdSpacing.xs,
      childPadding: EdgeInsets.zero,
      childMargin: const EdgeInsets.only(right: DdSpacing.sm),
      children: [
        for (final action in actions)
          SpeedDialChild(
            child: Icon(action.icon),
            label: action.label,
            labelStyle: DdTextStyles.label.copyWith(
              color: AppColors.textPrimary,
            ),
            labelBackgroundColor: AppColors.surfaceAlt,
            backgroundColor: action.selected
                ? AppColors.primary
                : action.danger
                ? AppColors.danger
                : AppColors.surfaceAlt,
            foregroundColor: action.selected
                ? AppColors.onPrimary
                : action.danger
                ? AppColors.onDanger
                : AppColors.textPrimary,
            onTap: action.onPressed,
          ),
      ],
      dialRoot: (context, open, toggle) => _DdSpeedDialTrigger(
        icon: open ? openIcon : icon,
        size: size,
        open: open,
        badge: badge,
        onPressed: toggle,
      ),
    );
  }
}

class _DdSpeedDialTrigger extends StatelessWidget {
  const _DdSpeedDialTrigger({
    required this.icon,
    required this.size,
    required this.open,
    required this.badge,
    required this.onPressed,
  });

  final IconData icon;
  final double size;
  final bool open;
  final bool badge;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: open ? 'Cerrar acciones' : 'Abrir acciones del escaneo',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DdIconButton(
                icon: icon,
                size: size,
                selected: open,
                onPressed: onPressed,
              ),
            ),
            if (badge)
              const Positioned(
                top: 1,
                right: 1,
                child: Icon(
                  Icons.cloud_done_outlined,
                  color: AppColors.success,
                  size: 13,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
