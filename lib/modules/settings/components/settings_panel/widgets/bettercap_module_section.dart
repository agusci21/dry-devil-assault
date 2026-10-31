import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';

/// Bettercap module settings tab.
///
/// Exposes the Nmap assist level: Bettercap always discovers first and Nmap is
/// only an optional background complement. The section title lives in the
/// shell appbar, so the body stays flat to fit the 480x320 LCD without scroll.
final class BettercapModuleSection extends StatelessWidget {
  const BettercapModuleSection({
    super.key,
    required this.level,
    required this.onChanged,
  });

  /// Currently selected Nmap assistance level.
  final NmapAssistLevel level;

  /// Called when the operator picks another level.
  final ValueChanged<NmapAssistLevel> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _levelButton(NmapAssistLevel.off),
        const SizedBox(height: DdSpacing.xs),
        _levelButton(NmapAssistLevel.pingSweep),
        const SizedBox(height: DdSpacing.xs),
        _description(NmapAssistLevel.pingSweep),
        const SizedBox(height: DdSpacing.xs),
        _levelButton(NmapAssistLevel.deepNames),
        const SizedBox(height: DdSpacing.xs),
        _description(NmapAssistLevel.deepNames),
      ],
    );
  }

  Widget _levelButton(NmapAssistLevel option) {
    return DdButton(
      key: Key('settings-nmap-assist-${option.value}'),
      label: option.label,
      dense: true,
      selected: option == level,
      onPressed: () => onChanged(option),
    );
  }

  Widget _description(NmapAssistLevel option) {
    return DdText(
      option.description,
      variant: DdTextVariant.caption,
      color: AppColors.textSecondary,
    );
  }
}
