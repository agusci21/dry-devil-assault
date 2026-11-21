// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Aviso global de actividad de confianza (ping/pong, pareo, desvinculación).
///
/// Se muestra sobre cualquier pantalla del shell y se cierra solo o con el
/// botón. El color y el bullet identifican el transporte: HTTP verde, BT azul.
final class TrustEventBanner extends StatelessWidget {
  const TrustEventBanner({
    super.key,
    required this.event,
    required this.onDismiss,
  });

  final TrustEvent event;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final bluetooth = event.transport == PairingTransport.bt;
    final color = bluetooth ? AppColors.trustBluetooth : AppColors.trustHttp;
    final isError = event.kind == TrustEventKind.error;
    final title = switch (event.kind) {
      TrustEventKind.pingReceived => 'Ping!',
      TrustEventKind.pongReceived => 'Pong!',
      TrustEventKind.paired => 'Dispositivo vinculado',
      TrustEventKind.unpaired => 'Dispositivo desvinculado',
      TrustEventKind.error => event.message,
      _ => event.message,
    };
    final detail = event.deviceName.isEmpty
        ? (bluetooth ? 'Bluetooth' : 'HTTP')
        : '${event.deviceName} · ${bluetooth ? 'BT' : 'HTTP'}';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          DdSpacing.sm,
          DdSpacing.xs,
          DdSpacing.xs,
          DdSpacing.xs,
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
            const SizedBox(width: DdSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DdText(
                    title,
                    maxLines: isError ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  DdText(
                    detail,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: DdSpacing.xs),
            Semantics(
              button: true,
              label: 'Cerrar aviso de confianza',
              child: DdIconButton(
                icon: Icons.close,
                size: AppConstants.minTouchTarget,
                onPressed: onDismiss,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
