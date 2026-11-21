// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Tarjeta compacta de un dispositivo de confianza.
///
/// Tocar la tarjeta abre los detalles; ping y desvincular viven en la cabecera.
/// El ping se deshabilita mientras hay una medición en curso. No tiene footer.
final class TrustedDeviceCard extends StatelessWidget {
  const TrustedDeviceCard({
    super.key,
    required this.device,
    required this.onDetails,
    required this.onPing,
    required this.onUnpair,
    this.onComplete,
    this.completeEnabled = true,
    this.pinging = false,
  });

  final TrustedDevice device;
  final VoidCallback onDetails;
  final VoidCallback onPing;

  /// Abre la confirmación de desvinculación existente.
  final VoidCallback onUnpair;

  /// Pide al peer completar WiFi/Bluetooth sobre el canal de confianza.
  final VoidCallback? onComplete;

  /// Mantiene visible el icono mientras el cubit está ocupado.
  final bool completeEnabled;
  final bool pinging;

  @override
  Widget build(BuildContext context) {
    final transportColor = device.transport == TrustTransport.http
        ? AppColors.trustHttp
        : AppColors.trustBluetooth;
    final transportLabel = device.transport == TrustTransport.http
        ? 'HTTP'
        : 'Bluetooth';

    return Semantics(
      button: true,
      label: 'Detalles de ${device.label}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onDetails,
        child: DdPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DdText(
                      device.label,
                      variant: DdTextVariant.heading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.sm),
                  if (onComplete != null)
                    Semantics(
                      button: true,
                      label: 'Completar pareo de ${device.label}',
                      child: DdIconButton(
                        icon: Icons.sync_alt,
                        size: AppConstants.minTouchTarget,
                        onPressed: completeEnabled ? onComplete : null,
                      ),
                    ),
                  if (onComplete != null) const SizedBox(width: DdSpacing.xs),
                  Semantics(
                    button: true,
                    label: 'Ping a ${device.label}',
                    child: DdIconButton(
                      icon: Icons.network_check,
                      size: AppConstants.minTouchTarget,
                      onPressed: pinging ? null : onPing,
                    ),
                  ),
                  const SizedBox(width: DdSpacing.xs),
                  Semantics(
                    button: true,
                    label: 'Desvincular ${device.label}',
                    child: DdIconButton(
                      icon: Icons.link_off,
                      size: AppConstants.minTouchTarget,
                      danger: true,
                      onPressed: onUnpair,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DdSpacing.xs),
              Row(
                children: [
                  _TransportBullet(color: transportColor),
                  const SizedBox(width: DdSpacing.xs),
                  DdText(
                    transportLabel,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              DdInfoRow(
                label: 'GUID',
                value: _shortGuid(device.deviceId),
                mono: true,
              ),
              DdInfoRow(
                label: 'Huella',
                value: _shortFingerprint(device.fingerprint),
                mono: true,
              ),
              DdInfoRow(
                label: 'Último contacto',
                value: Format.compactDateTime(device.lastSeenAt),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Primeros 8 y últimos 4 caracteres del GUID.
  String _shortGuid(String value) {
    if (value.length <= 14) {
      return value;
    }
    return '${value.substring(0, 8)}…${value.substring(value.length - 4)}';
  }

  /// Resume la huella como `primeros16…últimos4`.
  String _shortFingerprint(String fingerprint) {
    if (fingerprint.length <= 20) {
      return fingerprint;
    }
    return '${fingerprint.substring(0, 16)}…'
        '${fingerprint.substring(fingerprint.length - 4)}';
  }
}

/// Punto de color que identifica el transporte del enlace.
final class _TransportBullet extends StatelessWidget {
  const _TransportBullet({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
