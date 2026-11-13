import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_number_stepper.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_mode_detector.dart';

/// Step 6: advanced options.
final class AdvancedStep extends StatelessWidget {
  const AdvancedStep({super.key, required this.state, required this.cubit});

  final HashcatState state;
  final HashcatCubit cubit;

  static const int minHashMode = 0;
  static const int maxHashMode = 99999;
  static const int minTempThresholdC = 40;
  static const int maxTempThresholdC = 100;

  @override
  Widget build(BuildContext context) {
    final detectedMode = _detectedMode;
    final effectiveMode =
        state.hashModeOverride ?? detectedMode ?? HashcatModeDetector.wpaMode;

    return DdPanel(
      title: 'Opciones avanzadas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            'Ajustes opcionales de modo, temperatura y forzado.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.md),
          _sectionLabel('Modo de hash'),
          DdNumberStepper(
            label: 'Modo -m',
            display: effectiveMode.toString(),
            decrementKey: const ValueKey<String>('hash-mode-decrement'),
            incrementKey: const ValueKey<String>('hash-mode-increment'),
            onStep: _stepHashMode,
            editValue: '$effectiveMode',
            onValueSubmitted: (raw) {
              final parsed = int.tryParse(raw.trim());
              if (parsed == null) return;
              cubit.setHashModeOverride(parsed <= 0 ? null : parsed);
            },
            validate: (raw) {
              final parsed = int.tryParse(raw.trim());
              if (parsed == null) return 'Ingresá un número (0 = auto)';
              if (parsed < minHashMode || parsed > maxHashMode) {
                return 'Usá $minHashMode–$maxHashMode';
              }
              return null;
            },
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
            ],
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            detectedMode == null
                ? 'Detectado: sin captura seleccionada.'
                : 'Detectado: $detectedMode · WPA/PMKID (familia 22000).',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          DdText(
            state.hashModeOverride == null
                ? 'Usando el modo detectado automáticamente.'
                : 'Modo forzado: ${state.hashModeOverride}.',
            variant: DdTextVariant.caption,
            color: state.hashModeOverride == null
                ? AppColors.textSecondary
                : AppColors.primary,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdButton(
            key: const ValueKey<String>('hash-mode-auto'),
            label: 'Auto (modo detectado)',
            icon: Icons.refresh,
            dense: true,
            onPressed: state.hashModeOverride == null
                ? null
                : () => cubit.setHashModeOverride(null),
          ),
          const SizedBox(height: DdSpacing.md),
          _sectionLabel('Temperatura'),
          DdButton(
            key: const ValueKey<String>('auto-pause-toggle'),
            label: state.autoPauseEnabled
                ? 'Auto-pausa térmica: activada'
                : 'Auto-pausa térmica: desactivada',
            icon: Icons.thermostat,
            selected: state.autoPauseEnabled,
            onPressed: () => cubit.setAutoPause(!state.autoPauseEnabled),
          ),
          const SizedBox(height: DdSpacing.sm),
          Opacity(
            key: const ValueKey<String>('temp-threshold-control'),
            opacity: state.autoPauseEnabled ? 1 : 0.5,
            child: IgnorePointer(
              ignoring: !state.autoPauseEnabled,
              child: DdNumberStepper(
                label: 'Umbral de pausa',
                display: '${state.tempThresholdC} °C',
                decrementKey: const ValueKey<String>(
                  'temp-threshold-decrement',
                ),
                incrementKey: const ValueKey<String>(
                  'temp-threshold-increment',
                ),
                onStep: _stepTempThreshold,
                editValue: '${state.tempThresholdC}',
                onValueSubmitted: (raw) {
                  final parsed = int.tryParse(raw.trim());
                  if (parsed == null) return;
                  cubit.setTempThreshold(parsed);
                },
                validate: (raw) {
                  final parsed = int.tryParse(raw.trim());
                  if (parsed == null) return 'Ingresá un número';
                  if (parsed < minTempThresholdC ||
                      parsed > maxTempThresholdC) {
                    return 'Usá $minTempThresholdC–$maxTempThresholdC °C';
                  }
                  return null;
                },
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
              ),
            ),
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Aviso a 75 °C, pausa al umbral configurado.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          if (!state.autoPauseEnabled)
            const DdText(
              'Auto-pausa desactivada: el umbral se conserva.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          const SizedBox(height: DdSpacing.md),
          _sectionLabel('Forzado'),
          DdButton(
            key: const ValueKey<String>('force-toggle'),
            label: state.force
                ? 'Forzar (--force): activado'
                : 'Forzar (--force)',
            icon: Icons.warning_amber,
            selected: state.force,
            onPressed: () => cubit.setForce(!state.force),
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdAlert(
            message:
                '--force puede inestabilizar el driver o la GPU. Usalo solo si '
                'hashcat falla al inicializar el backend.',
          ),
          const SizedBox(height: DdSpacing.md),
          const DdInfoRow(
            label: 'Temperatura',
            value: 'sensor del SoC (thermal_zone0)',
          ),
          const DdText(
            'El sensor hwmon es solo informativo: no se usa para la pausa y no '
            'se añade ninguna flag.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          DdInfoRow(
            label: 'Refresco de estado',
            value: 'cada ${state.profile.statusTimerSeconds} s',
          ),
        ],
      ),
    );
  }

  int? get _detectedMode {
    final path = state.selectedHash?.hashPath;
    if (path == null || path.trim().isEmpty) return null;
    return HashcatModeDetector.detect(path);
  }

  void _stepHashMode(int step) {
    final base =
        state.hashModeOverride ?? _detectedMode ?? HashcatModeDetector.wpaMode;
    final next = (base + step).clamp(minHashMode, maxHashMode);
    cubit.setHashModeOverride(next <= 0 ? null : next);
  }

  void _stepTempThreshold(int step) {
    final next = (state.tempThresholdC + step).clamp(
      minTempThresholdC,
      maxTempThresholdC,
    );
    cubit.setTempThreshold(next);
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: DdSpacing.xs),
      child: DdText(
        label,
        variant: DdTextVariant.label,
        color: AppColors.primary,
      ),
    );
  }
}
