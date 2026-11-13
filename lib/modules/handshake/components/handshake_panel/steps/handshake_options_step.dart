import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_number_stepper.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

/// Step 3: aggressiveness, auto-stop and time limit.
final class HandshakeOptionsStep extends StatelessWidget {
  const HandshakeOptionsStep({
    super.key,
    required this.state,
    required this.cubit,
  });

  final HandshakeState state;
  final HandshakeCubit cubit;

  @override
  Widget build(BuildContext context) {
    final config = state.config;
    final targets = config.targets;
    final target = config.target;
    final scope = _targetLabel(targets);
    WirelessInterface? selectedInterface;
    for (final interface in state.interfaces) {
      if (interface.name == config.interfaceName) {
        selectedInterface = interface;
        break;
      }
    }
    final knownBands = selectedInterface?.bands ?? const <int>{};
    final supports5 = knownBands.isEmpty || knownBands.contains(2);
    final globalShortDuration =
        targets.isEmpty &&
        (config.durationMinutes == 0 || config.durationMinutes < 15);
    final activeAirmonWithoutTarget =
        !config.passive &&
        targets.isEmpty &&
        state.backend == HandshakeBackend.airmon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdExpansionPanel(
          title: 'Modo de captura',
          subtitle: config.passive ? 'Pasivo (recomendado)' : 'Activo',
          icon: Icons.shield_outlined,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdButton(
                label: config.passive ? 'Modo pasivo' : 'Modo activo',
                icon: config.passive
                    ? Icons.visibility_outlined
                    : Icons.flash_on,
                selected: config.passive,
                dense: true,
                onPressed: () => cubit.setPassive(!config.passive),
              ),
              const SizedBox(height: DdSpacing.xs),
              DdText(
                config.passive
                    ? 'Escucha y salta de canal. No asocia, no desautentica y '
                          'no responde a clientes.'
                    : targets.isEmpty
                    ? 'Modo activo global: hcxdumptool puede asociarse o '
                          'desautenticar clientes de cualquier AP visible para '
                          'forzar el handshake. Puede generar más tráfico.'
                    : 'Puede desautenticar clientes de las redes seleccionadas '
                          'para forzar el handshake.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
              if (activeAirmonWithoutTarget) ...[
                const SizedBox(height: DdSpacing.sm),
                const DdAlert(
                  message:
                      'Con airmon-ng y «Todas las redes» no se enviarán '
                      'desautenticaciones; la captura será pasiva. Seleccioná '
                      'una red concreta para forzar el handshake.',
                ),
              ],
              const SizedBox(height: DdSpacing.sm),
              if (targets.isEmpty)
                DdText(
                  'Con «Todas las redes» no hay auto-stop por handshake: la '
                  'captura sigue hasta que la detengas o venza la duración. '
                  'Seleccioná una o más redes para habilitarlo.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                )
              else
                DdButton(
                  label: config.stopAfterFirstHandshake
                      ? 'Detener al primer handshake'
                      : 'Seguir capturando',
                  icon: config.stopAfterFirstHandshake
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                  dense: true,
                  selected: config.stopAfterFirstHandshake,
                  onPressed: () => cubit.setStopAfterFirstHandshake(
                    !config.stopAfterFirstHandshake,
                  ),
                ),
              const SizedBox(height: DdSpacing.sm),
              DdNumberStepper(
                label: 'Duración máxima',
                display: config.durationMinutes == 0
                    ? 'Sin límite'
                    : '${config.durationMinutes} min',
                decrementKey: const ValueKey<String>('handshake-duration-dec'),
                incrementKey: const ValueKey<String>('handshake-duration-inc'),
                onStep: (delta) {
                  final current = config.durationMinutes;
                  var next = current + delta;
                  if (next < 0) next = 0;
                  if (next > 120) next = 120;
                  cubit.setDurationMinutes(next);
                },
                editValue: '${config.durationMinutes}',
                onValueSubmitted: (raw) {
                  final parsed = int.tryParse(raw.trim()) ?? 0;
                  cubit.setDurationMinutes(parsed.clamp(0, 120).toInt());
                },
                validate: (raw) {
                  final value = raw.trim();
                  if (value.isEmpty) return null;
                  final parsed = int.tryParse(value);
                  if (parsed == null || parsed < 0 || parsed > 120) {
                    return 'Usá 0–120 minutos (0 = sin límite)';
                  }
                  return null;
                },
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
              ),
              if (globalShortDuration) ...[
                const SizedBox(height: DdSpacing.xs),
                const DdText(
                  'Para un barrido global se recomienda una duración de 15-20 '
                  'minutos; con menos tiempo es probable que no se capture '
                  'ningún handshake.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Banda',
          subtitle: config.band.label,
          icon: Icons.wifi,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DdText(
                'Banda de captura',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.xs),
              for (final band in HandshakeBand.values) ...[
                DdButton(
                  label: band.label,
                  icon: band == HandshakeBand.auto
                      ? Icons.autorenew
                      : Icons.wifi,
                  selected: config.band == band,
                  dense: true,
                  onPressed: band == HandshakeBand.only5 && !supports5
                      ? null
                      : () => cubit.setBand(band),
                ),
                if (band != HandshakeBand.values.last)
                  const SizedBox(height: DdSpacing.xs),
              ],
              if (config.band == HandshakeBand.auto &&
                  state.effectiveBand != null) ...[
                const SizedBox(height: DdSpacing.xs),
                DdText(
                  'Auto se resolvió a ${state.effectiveBand!.label} para este '
                  'adaptador.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
              ],
              if (!supports5) ...[
                const SizedBox(height: DdSpacing.xs),
                const DdText(
                  'El adaptador seleccionado no soporta 5 GHz; esa opción '
                  'queda deshabilitada.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
              ],
              if (target != null) ...[
                const SizedBox(height: DdSpacing.xs),
                const DdText(
                  'En captura dirigida se usa el canal de la red elegida.',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Resumen',
          icon: Icons.summarize_outlined,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdInfoRow(label: 'Adaptador', value: config.interfaceName),
              DdInfoRow(label: 'Objetivo', value: scope),
              if (target != null) ...[
                DdInfoRow(label: 'BSSID', value: target.bssid, mono: true),
                DdInfoRow(label: 'Canal', value: '${target.channel}'),
              ] else if (targets.length > 1)
                DdInfoRow(
                  label: 'Redes seleccionadas',
                  value: '${targets.length}',
                ),
              DdInfoRow(
                label: 'Modo',
                value: config.passive ? 'Pasivo' : 'Activo',
              ),
              DdInfoRow(
                label: 'Duración',
                value: config.durationMinutes == 0
                    ? 'Sin límite'
                    : '${config.durationMinutes} min',
              ),
              DdInfoRow(label: 'Banda', value: config.band.label),
              if (state.effectiveBand != null)
                DdInfoRow(
                  label: 'Banda efectiva',
                  value: state.effectiveBand!.label,
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _targetLabel(List<WifiAccessPoint> targets) {
    return switch (targets.length) {
      0 => 'Todas las redes',
      1 => targets.first.displayName,
      _ => '${targets.length} redes',
    };
  }
}
