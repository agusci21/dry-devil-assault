import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_option_tile.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

/// Step 1: tool status, root warning and WLAN adapter selection.
final class HandshakeAdapterStep extends StatelessWidget {
  const HandshakeAdapterStep({
    super.key,
    required this.state,
    required this.cubit,
  });

  final HandshakeState state;
  final HandshakeCubit cubit;

  WirelessInterface? get _selected {
    for (final item in state.interfaces) {
      if (item.name == state.config.interfaceName) return item;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final info = state.toolInfo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdExpansionPanel(
          title: 'Herramientas',
          subtitle: info?.summary ?? 'Comprobando…',
          icon: Icons.build_outlined,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.environmentError != null)
                DdAlert(
                  message: state.environmentError!,
                  onRetry: cubit.retryEnvironment,
                )
              else if (info != null) ...[
                if (info.hcx case final hcx?)
                  DdInfoRow(
                    label: 'hcxdumptool',
                    value: hcx.dumpToolVersion,
                    mono: true,
                  ),
                DdInfoRow(
                  label: 'hcxpcapngtool',
                  value:
                      info.convertToolVersion ??
                      'no instalado (solo captura .cap)',
                  mono: true,
                ),
                if (info.airmonAvailable)
                  const DdInfoRow(label: 'airmon-ng', value: 'disponible'),
                if (info.airodumpAvailable)
                  const DdInfoRow(label: 'airodump-ng', value: 'disponible'),
                if (info.availableBackends.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.sm),
                  const DdText(
                    'Backend de captura',
                    variant: DdTextVariant.label,
                  ),
                  const SizedBox(height: DdSpacing.xs),
                  for (final backend in info.availableBackends) ...[
                    HandshakeOptionTile(
                      icon: backend.isHcx
                          ? Icons.terminal
                          : Icons.wifi_tethering,
                      title: backend.label,
                      subtitle: backend.description,
                      selected: state.backend == backend,
                      onTap: () => cubit.selectBackend(backend),
                    ),
                    const SizedBox(height: DdSpacing.xs),
                  ],
                ],
              ],
              if (state.environmentKnown && !state.isRoot)
                DdAlert(message: state.privilegeWarning!),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Adaptador WiFi',
          subtitle: selected?.name ?? 'Sin seleccionar',
          icon: Icons.wifi,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.interfacesLoading)
                const DdProgress(label: 'Buscando adaptadores…')
              else if (state.interfacesError != null)
                DdAlert(
                  message: state.interfacesError!,
                  onRetry: cubit.refreshInterfaces,
                )
              else if (state.interfaces.isEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const DdText(
                      'No se encontraron interfaces WiFi. Conecta un adaptador '
                      'USB compatible con monitor mode.',
                      variant: DdTextVariant.body,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: DdSpacing.sm),
                    DdButton(
                      label: 'Actualizar adaptadores',
                      icon: Icons.refresh,
                      dense: true,
                      onPressed: cubit.refreshInterfaces,
                    ),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in state.interfaces) ...[
                      HandshakeOptionTile(
                        icon: item.isMonitor
                            ? Icons.visibility_outlined
                            : Icons.wifi,
                        title: item.name,
                        subtitle: item.summary,
                        selected: item.name == state.config.interfaceName,
                        onTap: () => cubit.selectInterface(item.name),
                      ),
                      const SizedBox(height: DdSpacing.xs),
                    ],
                  ],
                ),
              const SizedBox(height: DdSpacing.sm),
              DdButton(
                label: state.scanning ? 'Buscando redes…' : 'Buscar redes',
                icon: Icons.wifi_find,
                onPressed:
                    state.backend != null &&
                        state.config.hasInterface &&
                        !state.scanning
                    ? cubit.nextStep
                    : null,
              ),
              const SizedBox(height: DdSpacing.xs),
              const DdText(
                'La búsqueda usa rcascan (HCX) o nmcli continuo (airmon) '
                'según el backend. No ataca ninguna red.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
