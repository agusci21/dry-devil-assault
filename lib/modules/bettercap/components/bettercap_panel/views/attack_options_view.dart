import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_checkbox.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Pantalla posterior a la selección de técnicas.
///
/// Aquí viven la duración y las opciones avanzadas. Los botones de acción
/// (iniciar, detener, aplicar) permanecen en la cabecera; el cuerpo sólo
/// informa y permite elegir valores.
final class BettercapAttackOptionsView extends StatelessWidget {
  const BettercapAttackOptionsView({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final draft = state.draft;
        final locked = state.isAttackActive || state.busy;
        final hasArp =
            draft.isSelected(BettercapTechnique.arpSpoof) ||
            draft.isSelected(BettercapTechnique.arpBan);
        final hasSniff = draft.isSelected(BettercapTechnique.netSniff);
        final wireless = state.interfaces.any(
          (interface) =>
              interface.name == state.effectiveInterface &&
              interface.isWireless,
        );
        final presets = BettercapConstants.planDurationPresets;
        final durationIndex = _indexFor(presets, draft.durationMinutes);
        final interval = draft.arp.intervalMs ?? 1000;

        return Container(
          key: const ValueKey<String>('bettercap-view-options'),
          child: DdScrollArea(
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const DdText(
                  'Opciones del ataque',
                  variant: DdTextVariant.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (state.error != null ||
                    state.validationErrors.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.xs),
                  DdAlert(
                    key: const ValueKey<String>('bettercap-options-errors'),
                    message: [
                      if (state.error != null)
                        BettercapExceptionTexts.textForError(state.error!),
                      for (final error in state.validationErrors)
                        BettercapExceptionTexts.textForError(error),
                    ].join(' · '),
                  ),
                ],
                const SizedBox(height: DdSpacing.xs),
                const DdText(
                  'Duración',
                  variant: DdTextVariant.label,
                  color: AppColors.textSecondary,
                ),
                Row(
                  children: [
                    DdIconButton(
                      key: const ValueKey<String>(
                        'bettercap-duration-previous',
                      ),
                      icon: Icons.chevron_left,
                      size: 48,
                      onPressed: locked || durationIndex <= 0
                          ? null
                          : () => _setDuration(presets[durationIndex - 1]),
                    ),
                    Expanded(
                      child: Center(
                        child: DdText(
                          _durationLabel(presets[durationIndex]),
                          key: const ValueKey<String>(
                            'bettercap-duration-value',
                          ),
                          variant: DdTextVariant.heading,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    DdIconButton(
                      key: const ValueKey<String>('bettercap-duration-next'),
                      icon: Icons.chevron_right,
                      size: 48,
                      onPressed: locked || durationIndex >= presets.length - 1
                          ? null
                          : () => _setDuration(presets[durationIndex + 1]),
                    ),
                  ],
                ),
                if (hasArp) ...[
                  const SizedBox(height: DdSpacing.sm),
                  const DdText(
                    'ARP',
                    variant: DdTextVariant.label,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  DdCheckbox(
                    key: const ValueKey<String>('bettercap-arp-internal'),
                    label: 'Incluir tráfico interno de la LAN',
                    value: draft.arp.internal,
                    onChanged: locked
                        ? null
                        : (value) => cubit.updateDraft(
                            draft.copyWith(
                              arp: draft.arp.copyWith(internal: value),
                            ),
                          ),
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  DdCheckbox(
                    key: const ValueKey<String>('bettercap-arp-exclude-device'),
                    label: 'Excluir IP del dispositivo',
                    value: draft.arp.excludeDevice,
                    onChanged: locked
                        ? null
                        : (value) => cubit.updateDraft(
                            draft.copyWith(
                              arp: draft.arp.copyWith(excludeDevice: value),
                            ),
                          ),
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  const DdText('Intervalo ARP', variant: DdTextVariant.label),
                  const SizedBox(height: DdSpacing.xs),
                  _IntervalButton(
                    label: 'Normal · 1 s',
                    value: 1000,
                    selected: interval != 250 && interval != 3000,
                    onPressed: locked ? null : () => _setInterval(draft, 1000),
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  _IntervalButton(
                    label: 'Súper agresivo · 0.25 s',
                    value: 250,
                    selected: interval == 250,
                    onPressed: locked ? null : () => _setInterval(draft, 250),
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  _IntervalButton(
                    label: 'Sigiloso · 3 s',
                    value: 3000,
                    selected: interval == 3000,
                    onPressed: locked ? null : () => _setInterval(draft, 3000),
                  ),
                  if (wireless) ...[
                    const SizedBox(height: DdSpacing.xs),
                    DdCheckbox(
                      key: const ValueKey<String>('bettercap-wifi-power-save'),
                      label: 'Desactivar ahorro de energía Wi-Fi',
                      value: draft.arp.powerSaveOff,
                      onChanged: locked
                          ? null
                          : (value) => cubit.updateDraft(
                              draft.copyWith(
                                arp: draft.arp.copyWith(powerSaveOff: value),
                              ),
                            ),
                    ),
                  ],
                ],
                if (hasSniff) ...[
                  const SizedBox(height: DdSpacing.sm),
                  const DdText(
                    'Captura',
                    variant: DdTextVariant.label,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  DdCheckbox(
                    key: const ValueKey<String>('bettercap-sniff-light'),
                    label: 'Captura ligera',
                    value: draft.sniff.lightCapture,
                    onChanged: locked
                        ? null
                        : (value) => cubit.updateDraft(
                            draft.copyWith(
                              sniff: draft.sniff.copyWith(lightCapture: value),
                            ),
                          ),
                  ),
                ],
                if (!hasArp && !hasSniff)
                  const DdText(
                    'Seleccioná una técnica en la pantalla anterior para '
                    'configurar opciones.',
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _setDuration(int minutes) {
    final draft = cubit.state.draft;
    cubit.updateDraft(draft.copyWith(durationMinutes: minutes));
  }

  void _setInterval(BettercapPlanDraft draft, int ms) {
    cubit.updateDraft(draft.copyWith(arp: draft.arp.copyWith(intervalMs: ms)));
  }
}

/// Índice del preset actual, o el más cercano si viene de un borrador viejo.
int _indexFor(List<int> values, int current) {
  final exact = values.indexOf(current);
  if (exact >= 0) return exact;
  if (current <= 0) return 0;
  for (var index = 0; index < values.length; index++) {
    if (values[index] >= current) return index;
  }
  return values.length - 1;
}

/// Etiqueta legible de la duración.
String _durationLabel(int minutes) {
  if (minutes <= 0) return 'Sin límite';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}

/// Botón de selección del intervalo ARP.
class _IntervalButton extends StatelessWidget {
  const _IntervalButton({
    required this.label,
    required this.value,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final int value;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return DdButton(
      key: ValueKey<String>('bettercap-arp-interval-$value'),
      label: label,
      dense: true,
      selected: selected,
      onPressed: onPressed,
    );
  }
}
