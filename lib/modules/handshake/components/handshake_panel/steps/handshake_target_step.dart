import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_option_tile.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';

/// Step 2: choose the target networks, or leave the selection empty for a
/// global capture.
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
    final targets = state.config.targets;
    final newAccessPoints = [
      for (final accessPoint in state.accessPoints)
        if (state.newAccessPointBssids.contains(accessPoint.bssid)) accessPoint,
    ];
    final selectionLabel = _selectionLabel(targets);
    return DdExpansionPanel(
      title: 'Red objetivo',
      subtitle: selectionLabel,
      icon: Icons.wifi_lock,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HandshakeOptionTile(
            icon: Icons.public,
            title: 'Todas las redes',
            subtitle:
                'Captura global: todos los canales/redes que permita el '
                'backend',
            selected: targets.isEmpty,
            onTap: cubit.clearTargets,
          ),
          const SizedBox(height: DdSpacing.xs),
          if (targets.isNotEmpty) ...[
            DdText(
              'Seleccionadas: '
              '${targets.map((target) => target.displayName).join(', ')}',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: DdSpacing.sm),
          ],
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
            DdAlert(message: state.scanError!, onRetry: cubit.startScan),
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
              '${newAccessPoints.length} nuevas · $selectionLabel',
              variant: DdTextVariant.label,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: DdSpacing.xs),
            for (final accessPoint in state.accessPoints) ...[
              _accessPointTile(
                accessPoint,
                selected: targets.any(
                  (target) => target.bssid == accessPoint.bssid,
                ),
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

  String _selectionLabel(List<WifiAccessPoint> targets) {
    return targets.isEmpty
        ? 'Todas las redes'
        : '${targets.length} seleccionadas';
  }

  Widget _accessPointTile(
    WifiAccessPoint accessPoint, {
    required bool selected,
    required bool isNew,
  }) {
    return HandshakeOptionTile(
      icon: _signalIcon(accessPoint),
      title: accessPoint.displayName,
      subtitle: '${accessPoint.bssid} · ${accessPoint.summary}',
      badge: isNew ? 'NUEVA' : null,
      footer: _activityFooter(accessPoint),
      selected: selected,
      onTap: () => cubit.selectAccessPoint(accessPoint),
    );
  }

  /// Compact, unlabeled dates for a network that already has history.
  ///
  /// Returns `null` when there is no activity so the tile keeps its original
  /// height instead of reserving an empty row.
  Widget? _activityFooter(WifiAccessPoint accessPoint) {
    final activity = state.networkActivity.find(
      bssid: accessPoint.bssid,
      ssid: accessPoint.ssid,
    );
    if (activity == null) return null;
    final dates = <Widget>[
      if (activity.lastCaptureAt case final date?)
        _compactActivity(
          key: ValueKey('handshake-activity-capture-${accessPoint.bssid}'),
          date: date,
          label: 'Última captura exitosa',
          color: AppColors.success,
        ),
      if (activity.lastCrackedAt case final date?)
        _compactActivity(
          key: ValueKey('handshake-activity-cracked-${accessPoint.bssid}'),
          date: date,
          label: 'Última captura crackeada',
          color: AppColors.info,
        ),
      if (activity.lastFailedAt case final date?)
        _compactActivity(
          key: ValueKey('handshake-activity-failed-${accessPoint.bssid}'),
          date: date,
          label: 'Último escaneo sin éxito',
          color: AppColors.warning,
        ),
    ];
    if (dates.isEmpty) return null;
    return Wrap(spacing: 8, runSpacing: 2, children: dates);
  }

  Widget _compactActivity({
    required Key key,
    required DateTime date,
    required String label,
    required Color color,
  }) {
    final text = Format.compactDateTime(date);
    return Semantics(
      label: '$label: $text',
      child: Tooltip(
        message: '$label: $text',
        child: DdText(
          text,
          key: key,
          variant: DdTextVariant.caption,
          color: color,
          maxLines: 1,
        ),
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
