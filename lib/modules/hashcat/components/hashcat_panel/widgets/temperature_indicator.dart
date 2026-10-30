import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';

/// Live temperature readout with the thermal policy applied.
///
/// The state is conveyed by the text, not only by the colour, so it stays
/// readable on the 480x320 LCD and for screen readers.
final class TemperatureIndicator extends StatelessWidget {
  const TemperatureIndicator({
    super.key,
    required this.currentC,
    required this.thresholdC,
    required this.autoPauseEnabled,
    required this.pausedThermal,
  });

  /// Last sensor reading in Celsius, or `null` when it is not available.
  final int? currentC;

  /// Temperature at which the optional auto-pause triggers.
  final int thresholdC;
  final bool autoPauseEnabled;
  final bool pausedThermal;

  @override
  Widget build(BuildContext context) {
    final policy = HashcatThermalPolicy(
      pauseCelsius: thresholdC.toDouble(),
      autoPauseEnabled: autoPauseEnabled,
    );
    final level = policy.levelFor(currentC?.toDouble());
    final levelLabel = currentC == null
        ? 'Sin lectura'
        : switch (level) {
            HashcatThermalLevel.normal => 'Normal',
            HashcatThermalLevel.warning => 'Aviso',
            HashcatThermalLevel.critical => 'Crítico',
          };
    final color = _colorFor(level, currentC == null);
    final reading = currentC == null
        ? 'Temperatura: —'
        : 'Temperatura: $currentC °C';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: '$reading. Estado: $levelLabel',
          child: Wrap(
            spacing: DdSpacing.sm,
            runSpacing: DdSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DdStatusIndicator(color: color, label: reading),
              DdText(
                levelLabel,
                key: const ValueKey<String>('temperature-level'),
                variant: DdTextVariant.label,
                color: color,
              ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          autoPauseEnabled
              ? 'Pausa automática a $thresholdC °C'
              : 'Pausa automática desactivada · no se pausará por temperatura',
          key: const ValueKey<String>('temperature-policy'),
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
        ),
        if (pausedThermal) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdAlert(
            key: ValueKey<String>('temperature-paused'),
            message: 'Pausado para proteger el equipo',
          ),
        ],
      ],
    );
  }

  static Color _colorFor(HashcatThermalLevel level, bool noReading) {
    if (noReading) return AppColors.textSecondary;
    return switch (level) {
      HashcatThermalLevel.normal => AppColors.primary,
      HashcatThermalLevel.warning => AppColors.warning,
      HashcatThermalLevel.critical => AppColors.danger,
    };
  }
}
