import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/formatters/relative_time.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';

/// Step 4: exact command preview and start button.
final class HandshakeConfirmStep extends StatelessWidget {
  const HandshakeConfirmStep({
    super.key,
    required this.state,
    required this.cubit,
  });

  final HandshakeState state;
  final HandshakeCubit cubit;

  @override
  Widget build(BuildContext context) {
    final command = state.command;
    if (command == null) {
      return const DdPanel(
        child: DdText(
          'Completa el adaptador para ver el comando.',
          variant: DdTextVariant.body,
          color: AppColors.textSecondary,
        ),
      );
    }
    final targets = state.config.targets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.privilegeWarning != null) ...[
          DdAlert(message: state.privilegeWarning!),
          const SizedBox(height: DdSpacing.sm),
        ],
        DdExpansionPanel(
          title: 'Red objetivo',
          subtitle: _targetLabel(targets),
          icon: Icons.wifi_lock,
          initiallyExpanded: true,
          child: targets.isEmpty
              ? const DdText(
                  'Captura global: no se filtra por BSSID; se conservarán los '
                  'hashes de todas las redes que aparezcan.',
                  variant: DdTextVariant.body,
                  color: AppColors.textSecondary,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final target in targets) ...[
                      DdText(
                        '${target.displayName} · ${target.bssid}',
                        variant: DdTextVariant.mono,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      ..._activityLines(target),
                      const SizedBox(height: DdSpacing.xs),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Comando a ejecutar',
          subtitle: state.backend?.label,
          icon: Icons.terminal,
          initiallyExpanded: true,
          child: DdText(command.display, variant: DdTextVariant.mono),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Resumen',
          icon: Icons.summarize_outlined,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdText(
                command.summary,
                variant: DdTextVariant.body,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.xs),
              DdText(
                'Detener al primer handshake: '
                '${state.config.stopAfterFirstHandshake ? 'sí' : 'no'}'
                '${state.config.stopAfterFirstHandshake && targets.length != 1 ? ' (solo con una red objetivo)' : ''}',
                variant: DdTextVariant.body,
                color: AppColors.textSecondary,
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

  /// Legends for the history already recorded for [target].
  ///
  /// Only non-null dates are rendered so a network without history adds no
  /// extra height to the step.
  List<Widget> _activityLines(WifiAccessPoint target) {
    final activity = state.networkActivity.find(
      bssid: target.bssid,
      ssid: target.ssid,
    );
    if (activity == null) return const [];
    return [
      if (activity.lastCaptureAt case final date?)
        _activityLine(
          key: ValueKey('handshake-last-capture-${target.bssid}'),
          label: 'Última captura exitosa',
          date: date,
          color: AppColors.success,
        ),
      if (activity.lastCrackedAt case final date?)
        _activityLine(
          key: ValueKey('handshake-last-cracked-${target.bssid}'),
          label: 'Última captura crackeada',
          date: date,
          color: AppColors.info,
        ),
      if (activity.lastFailedAt case final date?)
        _activityLine(
          key: ValueKey('handshake-last-failed-${target.bssid}'),
          label: 'Último escaneo sin éxito',
          date: date,
          color: AppColors.warning,
        ),
    ];
  }

  Widget _activityLine({
    required Key key,
    required String label,
    required DateTime date,
    required Color color,
  }) {
    return DdText(
      '$label: ${Format.dateTime(date)} · ${relative(date)}',
      key: key,
      variant: DdTextVariant.caption,
      color: color,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
