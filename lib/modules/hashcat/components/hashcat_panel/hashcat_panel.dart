import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';

/// Placeholder for the future Hashcat screen.
///
/// The capture flow navigates here after a successful conversion so the next
/// implementation (hashcat -m 22000) already has the captured hash context.
final class HashcatPanel extends StatelessWidget {
  const HashcatPanel({
    super.key,
    this.data,
    this.onReconnect,
    this.monitorMode = false,
    this.message,
  });

  final HashcatLaunchData? data;
  final VoidCallback? onReconnect;
  final bool monitorMode;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final data = this.data;
    return DdScrollArea(
      buttonSize: 40,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdPanel(
            title: 'Hashcat',
            child: DdText(
              data == null
                  ? 'Pantalla pendiente de implementar. Aquí se lanzará '
                        'hashcat -m 22000 sobre los hashes capturados.'
                  : 'Captura preparada para cracking. La ejecución de hashcat '
                        'se implementará en la siguiente fase.',
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
            ),
          ),
          if (data != null) ...[
            const SizedBox(height: DdSpacing.sm),
            if (onReconnect != null)
              DdButton(
                label: monitorMode
                    ? 'Volver a modo gestionado'
                    : 'Reconectar WiFi',
                icon: monitorMode ? Icons.portable_wifi_off : Icons.wifi,
                selected: monitorMode,
                onPressed: onReconnect,
              ),
            if (message != null) ...[
              const SizedBox(height: DdSpacing.sm),
              DdAlert(message: message!),
            ],
            const SizedBox(height: DdSpacing.sm),
            DdExpansionPanel(
              title: 'Captura',
              subtitle: data.targetLabel,
              icon: Icons.wifi_lock,
              initiallyExpanded: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DdText(
                    '${data.hashCount} hashes'
                    '${data.autoStopped ? ' · handshake detectado' : ''}',
                    variant: DdTextVariant.label,
                    color: AppColors.primary,
                  ),
                  if (data.hashPath != null) ...[
                    const SizedBox(height: DdSpacing.xs),
                    DdText(
                      data.hashPath!,
                      variant: DdTextVariant.mono,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ],
              ),
            ),
            if (data.networks.isNotEmpty) ...[
              const SizedBox(height: DdSpacing.sm),
              DdExpansionPanel(
                title: 'Redes',
                subtitle: '${data.networks.length}',
                icon: Icons.router_outlined,
                initiallyExpanded: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final network in data.networks) ...[
                      DdText(
                        network.ssid,
                        variant: DdTextVariant.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      DdText(
                        '${network.bssid} · ${network.eapolCount} EAPOL · '
                        '${network.pmkidCount} PMKID',
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: DdSpacing.xs),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
