import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_option_tile.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';

/// Step 2: choose one discovered access point.
///
/// On wide screens the networks discovered for the first time are shown in a
/// card on the right; on the 480x320 LCD the card is stacked below the list.
final class HandshakeTargetStep extends StatelessWidget {
  const HandshakeTargetStep({
    super.key,
    required this.state,
    required this.cubit,
  });

  final HandshakeState state;
  final HandshakeCubit cubit;

  @override
  Widget build(BuildContext context) {
    final target = state.config.target;
    final newAccessPoints = [
      for (final accessPoint in state.accessPoints)
        if (state.newAccessPointBssids.contains(accessPoint.bssid))
          accessPoint,
    ];
    final showNewPanel = state.accessPoints.isNotEmpty;
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTargetPanel(target, newAccessPoints),
        if (target != null) ...[
          const SizedBox(height: DdSpacing.sm),
          _buildSelectedPanel(target),
        ],
      ],
    );
    if (!showNewPanel) return left;

    final right = _buildNewNetworksPanel(newAccessPoints, target);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: DdSpacing.sm),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: left),
            const SizedBox(width: DdSpacing.md),
            Expanded(flex: 4, child: right),
          ],
        );
      },
    );
  }

  Widget _buildTargetPanel(
    WifiAccessPoint? target,
    List<WifiAccessPoint> newAccessPoints,
  ) {
    return DdExpansionPanel(
      title: 'Red objetivo',
      subtitle: target == null ? 'Sin seleccionar' : target.displayName,
      icon: Icons.wifi_lock,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.scanning) ...[
            const DdProgress(label: 'Buscando redes cercanas…'),
            const SizedBox(height: DdSpacing.sm),
            DdButton(
              label: 'Detener búsqueda',
              icon: Icons.stop,
              danger: true,
              dense: true,
              onPressed: cubit.stopScan,
            ),
            const SizedBox(height: DdSpacing.xs),
            DdText(
              '${state.accessPoints.length} redes · '
              '${newAccessPoints.length} nuevas',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: DdSpacing.sm),
          ],
          if (state.scanError != null) ...[
            DdAlert(
              message: state.scanError!,
              onRetry: cubit.startScan,
            ),
            const SizedBox(height: DdSpacing.sm),
          ],
          if (state.accessPoints.isEmpty)
            if (!state.scanning)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DdText(
                    'No hay redes en la lista. Pulsa Buscar de nuevo o '
                    'cambia de adaptador.',
                    variant: DdTextVariant.body,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: DdSpacing.sm),
                  DdButton(
                    label: 'Buscar redes',
                    icon: Icons.wifi_find,
                    onPressed: state.config.hasInterface
                        ? cubit.startScan
                        : null,
                  ),
                ],
              )
            else
              const DdText(
                'Esperando redes…',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              )
          else ...[
            DdText(
              '${state.accessPoints.length} redes · '
              '${newAccessPoints.length} nuevas · elige una',
              variant: DdTextVariant.label,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: DdSpacing.xs),
            for (final accessPoint in state.accessPoints) ...[
              _accessPointTile(
                accessPoint,
                target,
                isNew: state.newAccessPointBssids.contains(accessPoint.bssid),
              ),
              const SizedBox(height: DdSpacing.xs),
            ],
            if (!state.scanning) ...[
              const SizedBox(height: DdSpacing.xs),
              DdButton(
                label: 'Buscar de nuevo',
                icon: Icons.refresh,
                dense: true,
                onPressed: cubit.startScan,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildNewNetworksPanel(
    List<WifiAccessPoint> newAccessPoints,
    WifiAccessPoint? target,
  ) {
    return DdExpansionPanel(
      title: 'Redes nuevas',
      subtitle: '${newAccessPoints.length}',
      icon: Icons.fiber_new,
      initiallyExpanded: true,
      child: newAccessPoints.isEmpty
          ? const DdText(
              'Sin redes nuevas en esta búsqueda.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final accessPoint in newAccessPoints) ...[
                  _accessPointTile(accessPoint, target, isNew: true),
                  const SizedBox(height: DdSpacing.xs),
                ],
              ],
            ),
    );
  }

  Widget _accessPointTile(
    WifiAccessPoint accessPoint,
    WifiAccessPoint? target, {
    required bool isNew,
  }) {
    return HandshakeOptionTile(
      icon: _signalIcon(accessPoint),
      title: accessPoint.displayName,
      subtitle: '${accessPoint.bssid} · ${accessPoint.summary}',
      badge: isNew ? 'NUEVA' : null,
      selected: accessPoint.bssid == target?.bssid,
      onTap: () => cubit.selectAccessPoint(accessPoint),
    );
  }

  Widget _buildSelectedPanel(WifiAccessPoint target) {
    return DdExpansionPanel(
      title: 'Objetivo seleccionado',
      subtitle: target.ssid.isEmpty ? target.bssid : target.ssid,
      icon: Icons.check_circle_outline,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(target.displayName, variant: DdTextVariant.label),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            '${target.bssid}\n${target.summary} · ${target.security}',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'La captura se fijará al canal de esta red. En modo pasivo no se '
            'enviarán tramas de ataque.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  IconData _signalIcon(WifiAccessPoint accessPoint) {
    if (accessPoint.signalDbm >= -55) return Icons.signal_wifi_4_bar;
    if (accessPoint.signalDbm >= -70) return Icons.network_wifi_3_bar;
    if (accessPoint.signalDbm >= -82) return Icons.network_wifi_2_bar;
    return Icons.network_wifi_1_bar;
  }
}
