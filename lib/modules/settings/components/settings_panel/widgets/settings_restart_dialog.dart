import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';

/// Compact modal shown right after the settings are persisted.
///
/// It replaces the old inline alert and button so the body keeps its size on
/// the 480x320 compact display. [onRestart] closes the dialog and restarts the
/// app; [onLater] only closes it.
final class SettingsRestartDialog extends StatelessWidget {
  const SettingsRestartDialog({
    super.key,
    required this.onRestart,
    required this.onLater,
  });

  final VoidCallback onRestart;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(DdSpacing.md),
      child: DdPanel(
        title: 'Reinicio necesario',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DdButton(
              key: const ValueKey('settings-restart-now'),
              label: 'Reiniciar ahora',
              icon: Icons.restart_alt,
              onPressed: onRestart,
            ),
            const SizedBox(height: DdSpacing.sm),
            DdButton(
              key: const ValueKey('settings-restart-later'),
              label: 'Reiniciaré luego',
              onPressed: onLater,
            ),
          ],
        ),
      ),
    );
  }
}
