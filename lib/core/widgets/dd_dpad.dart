import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';

/// On-screen directional pad (up/down/left/right + OK).
///
/// Because the device is touch-only and there is no scroll, list navigation is
/// driven by these large on-screen buttons. Each callback may be `null` to
/// render the corresponding key disabled.
final class DdDpad extends StatelessWidget {
  const DdDpad({
    super.key,
    this.onUp,
    this.onDown,
    this.onLeft,
    this.onRight,
    this.onOk,
  });

  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;
  final VoidCallback? onOk;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _DdPadKey(icon: Icons.keyboard_arrow_up, onPressed: onUp),
        const SizedBox(height: DdSpacing.sm),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _DdPadKey(icon: Icons.keyboard_arrow_left, onPressed: onLeft),
            const SizedBox(width: DdSpacing.sm),
            _DdPadOk(onPressed: onOk),
            const SizedBox(width: DdSpacing.sm),
            _DdPadKey(icon: Icons.keyboard_arrow_right, onPressed: onRight),
          ],
        ),
        const SizedBox(height: DdSpacing.sm),
        _DdPadKey(icon: Icons.keyboard_arrow_down, onPressed: onDown),
      ],
    );
  }
}

class _DdPadKey extends StatelessWidget {
  const _DdPadKey({required this.icon, this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppConstants.largeControlSize,
      height: AppConstants.largeControlSize,
      child: Material(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Icon(icon, color: AppColors.textPrimary, size: 30),
        ),
      ),
    );
  }
}

class _DdPadOk extends StatelessWidget {
  const _DdPadOk({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppConstants.largeControlSize,
      height: AppConstants.largeControlSize,
      child: Material(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: const Icon(Icons.check, color: AppColors.onPrimary, size: 30),
        ),
      ),
    );
  }
}
