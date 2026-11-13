import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_number_stepper.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Debug HTTP console configuration: enable toggle, preset ports and a
/// touch-only stepper for any other port.
final class DebugConsoleSection extends StatelessWidget {
  const DebugConsoleSection({
    super.key,
    required this.enabled,
    required this.port,
    required this.onEnabledChanged,
    required this.onPortChanged,
  });

  /// Preset ports offered as one-tap buttons.
  static const List<int> presetPorts = <int>[80, 8080, 8081, 9090];

  final bool enabled;
  final int port;
  final ValueChanged<bool> onEnabledChanged;
  final ValueChanged<int> onPortChanged;

  @override
  Widget build(BuildContext context) {
    return DdExpansionPanel(
      title: 'Consola de depuración',
      subtitle: enabled ? 'Puerto $port' : 'Desactivada',
      icon: Icons.terminal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdButton(
            key: const Key('settings-debug-toggle'),
            label: enabled ? 'Consola activa' : 'Consola desactivada',
            icon: enabled ? Icons.check_box : Icons.check_box_outline_blank,
            selected: enabled,
            onPressed: () => onEnabledChanged(!enabled),
          ),
          const SizedBox(height: DdSpacing.sm),
          Wrap(
            spacing: DdSpacing.sm,
            runSpacing: DdSpacing.sm,
            children: [
              for (final preset in presetPorts)
                SizedBox(
                  width: 88,
                  child: DdButton(
                    key: Key('settings-port-$preset'),
                    label: '$preset',
                    dense: true,
                    selected: preset == port,
                    onPressed: () => onPortChanged(preset),
                  ),
                ),
            ],
          ),
          const SizedBox(height: DdSpacing.sm),
          DdNumberStepper(
            label: 'Puerto',
            display: '$port',
            onStep: (delta) => onPortChanged(port + delta),
            decrementKey: const Key('settings-port-down'),
            incrementKey: const Key('settings-port-up'),
            editValue: '$port',
            onValueSubmitted: (raw) {
              final parsed = int.tryParse(raw.trim());
              if (parsed == null) return;
              onPortChanged(parsed);
            },
            validate: (raw) {
              final parsed = int.tryParse(raw.trim());
              if (parsed == null || parsed < 1 || parsed > 65535) {
                return 'Puerto 1–65535';
              }
              return null;
            },
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
            ],
          ),
          if (port == 80) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'El puerto 80 requiere root (el servicio .deb lo es).',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ],
        ],
      ),
    );
  }
}
