import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';

/// Log level picker: one dense button per selectable level.
final class LogLevelSection extends StatelessWidget {
  const LogLevelSection({
    super.key,
    required this.logLevel,
    required this.onChanged,
  });

  /// Selectable levels. `fatal` is emitted by the code but not configurable
  /// from the kiosk.
  static const List<AppLogLevel> levels = <AppLogLevel>[
    AppLogLevel.debug,
    AppLogLevel.info,
    AppLogLevel.warning,
    AppLogLevel.error,
  ];

  final AppLogLevel logLevel;
  final ValueChanged<AppLogLevel> onChanged;

  @override
  Widget build(BuildContext context) {
    return DdExpansionPanel(
      title: 'Nivel de log',
      subtitle: logLevel.name,
      icon: Icons.tune,
      child: Wrap(
        spacing: DdSpacing.sm,
        runSpacing: DdSpacing.sm,
        children: [
          for (final level in levels)
            SizedBox(
              width: 92,
              child: DdButton(
                key: Key('settings-level-${level.name}'),
                label: level.name,
                dense: true,
                selected: level == logLevel,
                onPressed: () => onChanged(level),
              ),
            ),
        ],
      ),
    );
  }
}
