// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Tarjeta de un dispositivo de confianza.
///
/// Solo muestra [device] y delega las intenciones del operador en
/// [onDetails] y [onRevoke]; no resuelve casos de uso ni accede al locator.
final class TrustedDeviceCard extends StatelessWidget {
  const TrustedDeviceCard({
    super.key,
    required this.device,
    required this.onDetails,
    required this.onRevoke,
  });

  final TrustedDevice device;
  final VoidCallback onDetails;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      title: device.label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdInfoRow(label: 'ID', value: device.deviceId, mono: true),
          DdInfoRow(
            label: 'Transporte',
            value: device.transport == TrustTransport.http
                ? 'HTTP'
                : 'Bluetooth',
          ),
          DdInfoRow(
            label: 'Huella',
            value: _shortFingerprint(device.fingerprint),
            mono: true,
          ),
          DdInfoRow(
            label: 'Vinculado',
            value: Format.compactDateTime(device.pairedAt),
          ),
          const SizedBox(height: DdSpacing.sm),
          Row(
            children: [
              Expanded(
                child: DdButton(
                  label: 'Detalles',
                  icon: Icons.badge_outlined,
                  onPressed: onDetails,
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdButton(
                  label: 'Revocar',
                  icon: Icons.link_off,
                  danger: true,
                  onPressed: onRevoke,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Resume la huella como `primeros16…últimos4`; si es corta, la deja entera.
  String _shortFingerprint(String fingerprint) {
    if (fingerprint.length <= 20) {
      return fingerprint;
    }
    return '${fingerprint.substring(0, 16)}…'
        '${fingerprint.substring(fingerprint.length - 4)}';
  }
}
