import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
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
          child: DdText(
            command.summary,
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: DdSpacing.md),
        DdButton(
          label: state.environmentKnown
              ? 'Iniciar captura'
              : 'Comprobando entorno…',
          icon: Icons.play_arrow,
          onPressed: state.canExecute ? cubit.start : null,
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
