import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_number_stepper.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_choice_list.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_ip_picker.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_mac_picker.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';

/// Renders one [DosParamSpec] with its hybrid touch + keyboard control.
///
/// Every type maps to an existing design-system widget, so the whole wizard
/// stays operable without a keyboard. Numeric values keep their steppers and
/// can also be typed by tapping the value box, with the same validation.
final class DosParamField extends StatelessWidget {
  const DosParamField({
    super.key,
    required this.spec,
    required this.value,
    required this.onChanged,
    this.interfaceOptions = const [],
  });

  final DosParamSpec spec;
  final Object? value;
  final ValueChanged<Object?> onChanged;
  final List<String> interfaceOptions;

  int get _currentInt {
    final raw = value;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) {
      final parsed = int.tryParse(raw.trim());
      if (parsed != null) return parsed;
    }
    final fallback = spec.defaultValue;
    if (fallback is int) return fallback;
    if (fallback is num) return fallback.toInt();
    return spec.min ?? 0;
  }

  String get _currentText {
    final raw = value;
    if (raw == null) return spec.defaultValue?.toString() ?? '';
    return raw.toString();
  }

  void _step(int delta) {
    final configuredStep = spec.step ?? 1;
    final step = configuredStep <= 0 ? 1 : configuredStep;
    final min = spec.min ?? 0;
    final max = spec.max ?? 1000000;
    final next = (_currentInt + delta * step).clamp(min, max).toInt();
    if (next != _currentInt) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return switch (spec.type) {
      DosParamType.integer || DosParamType.port => _buildInteger(),
      DosParamType.boolean => _buildBoolean(),
      DosParamType.choice || DosParamType.payload => _buildChoice(),
      DosParamType.ip => _buildIp(),
      DosParamType.mac => _buildMac(),
      DosParamType.interface => _buildInterface(),
    };
  }

  int get _min => spec.min ?? 0;

  int get _max => spec.max ?? 1000000;

  String? _validateInt(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return 'Número inválido';
    if (parsed < _min || parsed > _max) {
      return 'Rango permitido: $_min–$_max';
    }
    return null;
  }

  void _submitInt(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < _min || parsed > _max) return;
    onChanged(parsed);
  }

  Widget _buildInteger() {
    return _withHelp(
      DdNumberStepper(
        label: spec.label,
        display: '$_currentInt',
        editValue: '$_currentInt',
        buttonSize: 40,
        valueWidth: 72,
        onStep: _step,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        validate: _validateInt,
        onValueSubmitted: _submitInt,
      ),
      showLabel: false,
    );
  }

  Widget _buildBoolean() {
    return _withHelp(
      DdSwitch(
        label: spec.label,
        subtitle: spec.help.isEmpty ? null : spec.help,
        value: value == true,
        onChanged: (next) => onChanged(next),
      ),
      showLabel: false,
      showHelp: false,
    );
  }

  Widget _buildChoice() {
    if (spec.choices.isEmpty) {
      return _withHelp(
        DdText(
          'Sin opciones disponibles.',
          variant: DdTextVariant.caption,
          color: AppColors.warning,
        ),
      );
    }
    return _withHelp(
      DosChoiceList<String>(
        choices: [
          for (final choice in spec.choices)
            DosChoice(value: choice.value, label: choice.label),
        ],
        value: _currentText,
        onChanged: (next) => onChanged(next),
      ),
    );
  }

  Widget _buildIp() {
    return _withHelp(
      DosIpPicker(
        label: spec.label,
        value: _currentText,
        onChanged: (next) => onChanged(next),
      ),
    );
  }

  Widget _buildMac() {
    final canClear = !spec.required && _currentText.isNotEmpty;
    return _withHelp(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DosMacPicker(
            label: spec.label,
            value: _currentText,
            onChanged: (next) => onChanged(next),
          ),
          if (canClear) ...[
            const SizedBox(height: DdSpacing.xs),
            DdButton(
              label: 'Usar valor automático (vacío)',
              icon: Icons.clear,
              dense: true,
              onPressed: () => onChanged(''),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInterface() {
    if (interfaceOptions.isEmpty) {
      return _withHelp(
        DdText(
          'No hay interfaces disponibles para esta técnica.',
          variant: DdTextVariant.caption,
          color: AppColors.warning,
        ),
      );
    }
    return _withHelp(
      DosChoiceList<String>(
        choices: [
          for (final option in interfaceOptions)
            DosChoice(value: option, label: option),
        ],
        value: _currentText,
        onChanged: (next) => onChanged(next),
      ),
    );
  }

  Widget _withHelp(
    Widget control, {
    bool showLabel = true,
    bool showHelp = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLabel) ...[
          DdText(spec.label, variant: DdTextVariant.label),
          const SizedBox(height: DdSpacing.xs),
        ],
        control,
        if (showHelp && spec.help.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.xs),
          DdText(
            spec.help,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ],
    );
  }
}
